// =============================================================================
// axi4_scoreboard.svh
//
// Checks, for every completed burst:
//   1. the response (BRESP / every RRESP beat) against the spec model
//   2. read data against a reference memory
//   3. error read beats return RDATA == 0
//   4. ID register value on CSR reads
// and keeps an expected model of WR_CNT / RD_CNT / STATUS that CSR sequences
// compare against at quiet points.
//
// ---------------------------------------------------------------------------
// The interesting part: reads that overlap writes in time
// ---------------------------------------------------------------------------
// AXI gives no ordering between the read and write channels. If a read and
// a write to the same byte are in flight together, the read may legally
// return the OLD or the NEW value. A naive scoreboard either fails falsely or
// (worse) is written to "skip" such reads and silently checks nothing.
//
// This scoreboard keeps a short per-byte HISTORY of (cycle, value) entries,
// committed at the W-beat handshake cycle (that is when the RTL writes).
// For read beat i the DUT sampled memory somewhere inside the window
//     [ws, we)   ws = AR handshake (beat 0) or handshake of beat i-1
//                we = handshake of beat i
// so every value the byte held inside that window is acceptable, and
// nothing else is. Reads are only checked once every write that started
// before the read finished has completed (otherwise its W beats might still
// be missing from the history) - they wait in 'pending_rd'.
// =============================================================================
`uvm_analysis_imp_decl(_start)
`uvm_analysis_imp_decl(_done)

class axi4_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(axi4_scoreboard)

  uvm_analysis_imp_start #(axi4_seq_item, axi4_scoreboard) start_imp;
  uvm_analysis_imp_done  #(axi4_seq_item, axi4_scoreboard) done_imp;

  axi4_env_cfg cfg;

  typedef struct {
    longint unsigned cyc;
    byte unsigned    val;
  } hist_t;
  localparam int HIST_DEPTH = 16;

  hist_t           hist [bit [31:0]][$];   // byte address -> history
  axi4_seq_item    inflight_wr[$];          // AW seen, B not yet
  axi4_seq_item    pending_rd[$];           // complete reads waiting to be checked

  // Spec-level state mirrored from observed traffic
  bit              exp_wr_protect;
  int unsigned     exp_wr_cnt, exp_rd_cnt;
  bit              exp_slverr_seen, exp_decerr_seen;

  // Statistics (printed in report_phase - read them, they tell you whether
  // the test actually checked anything)
  int unsigned n_wr, n_rd, n_err, n_mismatch;
  int unsigned n_bytes_checked, n_bytes_ambiguous, n_bytes_unknown;

  // Hazard coverage lives here because only the scoreboard knows about it
  covergroup cg_hazard with function sample(int unsigned n_candidates);
    option.per_instance = 1;
    cp_cand: coverpoint n_candidates {
      bins exact     = {1};
      bins old_or_new = {2};
      bins multi     = {[3:$]};
    }
  endgroup

  function new(string name, uvm_component parent);
    super.new(name, parent);
    start_imp = new("start_imp", this);
    done_imp  = new("done_imp", this);
    cg_hazard = new();
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (cfg == null && !uvm_config_db#(axi4_env_cfg)::get(this, "", "env_cfg", cfg))
      `uvm_fatal("NOCFG", "axi4_env_cfg not set")
  endfunction

  // ===========================================================================
  // Analysis inputs
  // ===========================================================================
  function void write_start(axi4_seq_item t);
    if (t.dir == AXI4_WRITE) inflight_wr.push_back(t);
  endfunction

  function void write_done(axi4_seq_item t);
    if (t.dir == AXI4_WRITE) begin
      foreach (inflight_wr[i]) if (inflight_wr[i] == t) begin inflight_wr.delete(i); break; end
      process_write(t);
      retry_pending_reads();
    end else begin
      if (read_blocked(t)) pending_rd.push_back(t);
      else                 check_read(t);
    end
  endfunction

  // A read can be checked once no write that started before it ended is open
  function bit read_blocked(axi4_seq_item r);
    foreach (inflight_wr[i]) if (inflight_wr[i].cyc_addr <= r.cyc_resp) return 1;
    return 0;
  endfunction

  function void retry_pending_reads();
    axi4_seq_item still[$];
    foreach (pending_rd[i]) begin
      if (read_blocked(pending_rd[i])) still.push_back(pending_rd[i]);
      else                             check_read(pending_rd[i]);
    end
    pending_rd = still;
  endfunction

  // ===========================================================================
  // Writes
  // ===========================================================================
  function void process_write(axi4_seq_item w);
    axi4_cause_e cause = axi4_expected_cause(cfg, w, exp_wr_protect);
    axi4_resp_e  exp   = axi4_cause_to_resp(cause);
    n_wr++;
    if (w.bresp != exp) begin
      n_mismatch++;
      `uvm_error("SB_BRESP", $sformatf("BRESP=%s expected %s (cause %s) : %s",
                                      w.bresp.name(), exp.name(), cause.name(), w.convert2string()))
    end
    update_status(exp);
    if (exp != AXI4_OKAY) begin n_err++; return; end

    if (axi4_in_mem(cfg, w.addr)) begin
      exp_wr_cnt++;
      foreach (w.data[i]) begin
        bit [31:0] ba    = w.beat_addr(i);
        bit [3:0]  lanes = w.strb[i] & axi4_lane_mask(ba, w.size);
        for (int b = 0; b < 4; b++) if (lanes[b]) begin
          bit [31:0] byte_addr = {ba[31:2], 2'(b)};
          hist_t e;
          e.cyc = w.cyc_beat[i];
          e.val = w.data[i][8*b +: 8];
          hist[byte_addr].push_back(e);
          if (hist[byte_addr].size() > HIST_DEPTH) void'(hist[byte_addr].pop_front());
        end
      end
    end else begin
      // CSR side effects that change expected behaviour
      bit [11:0] off = w.addr[11:0];
      if (off == CSR_OFF_CTRL && w.strb[0][0]) begin
        exp_wr_protect = w.data[0][0];
        if (w.data[0][1]) begin exp_wr_cnt = 0; exp_rd_cnt = 0; end
      end
      if (off == CSR_OFF_STATUS && w.strb[0][0]) begin
        if (w.data[0][0]) exp_slverr_seen = 0;
        if (w.data[0][1]) exp_decerr_seen = 0;
      end
    end
  endfunction

  function void update_status(axi4_resp_e r);
    if (r == AXI4_SLVERR) exp_slverr_seen = 1;
    if (r == AXI4_DECERR) exp_decerr_seen = 1;
  endfunction

  // ===========================================================================
  // Reads
  // ===========================================================================
  function void check_read(axi4_seq_item r);
    axi4_cause_e cause = axi4_expected_cause(cfg, r, exp_wr_protect);
    axi4_resp_e  exp   = axi4_cause_to_resp(cause);
    n_rd++;
    if (r.rdata.size() != r.num_beats()) begin
      n_mismatch++;
      `uvm_error("SB_RLEN", $sformatf("%0d beats returned, expected %0d : %s",
                                     r.rdata.size(), r.num_beats(), r.convert2string()))
      return;
    end
    update_status(exp);
    if (exp == AXI4_OKAY && axi4_in_mem(cfg, r.addr)) exp_rd_cnt++;
    if (exp != AXI4_OKAY) n_err++;

    foreach (r.rdata[i]) begin
      if (r.rresp[i] != exp) begin
        n_mismatch++;
        `uvm_error("SB_RRESP", $sformatf("beat %0d RRESP=%s expected %s (cause %s) : %s",
                                        i, r.rresp[i].name(), exp.name(), cause.name(), r.convert2string()))
      end
      if (exp != AXI4_OKAY) begin
        if (r.rdata[i] !== 32'd0) begin
          n_mismatch++;
          `uvm_error("SB_ERR_DATA", $sformatf("beat %0d of an error burst returned RDATA=%08h (expected 0) : %s",
                                             i, r.rdata[i], r.convert2string()))
        end
      end else if (axi4_in_mem(cfg, r.addr)) begin
        check_mem_beat(r, i);
      end else if (r.addr[11:0] == CSR_OFF_ID && r.rdata[i] !== CSR_ID_VALUE) begin
        n_mismatch++;
        `uvm_error("SB_CSR_ID", $sformatf("ID register read %08h expected %08h", r.rdata[i], CSR_ID_VALUE))
      end
    end
  endfunction

  function void check_mem_beat(axi4_seq_item r, int unsigned i);
    bit [31:0]       ba    = r.beat_addr(i);
    bit [3:0]        lanes = axi4_lane_mask(ba, r.size);
    longint unsigned ws    = (i == 0) ? r.cyc_addr : r.cyc_beat[i-1];
    longint unsigned we    = r.cyc_beat[i];
    for (int b = 0; b < 4; b++) if (lanes[b]) begin
      bit [31:0]    byte_addr = {ba[31:2], 2'(b)};
      byte unsigned got       = r.rdata[i][8*b +: 8];
      byte unsigned cands[$];
      bit           base_known = cfg.mem_init_zero;
      byte unsigned base_val   = 8'h00;
      bit           ok = 0;
      if (hist.exists(byte_addr)) begin
        foreach (hist[byte_addr][k]) begin
          if (hist[byte_addr][k].cyc < ws) begin
            base_val   = hist[byte_addr][k].val;
            base_known = 1;
          end else if (hist[byte_addr][k].cyc < we) begin
            cands.push_back(hist[byte_addr][k].val);
          end
        end
      end
      if (base_known) cands.push_front(base_val);
      if (cands.size() == 0) begin n_bytes_unknown++; continue; end
      foreach (cands[k]) if (cands[k] === got) ok = 1;
      if (cands.size() > 1) begin n_bytes_ambiguous++; cg_hazard.sample(cands.size()); end
      else cg_hazard.sample(1);
      n_bytes_checked++;
      if (!ok) begin
        string exp_s = "";
        foreach (cands[k]) exp_s = {exp_s, $sformatf("%02h ", cands[k])};
        n_mismatch++;
        `uvm_error("SB_DATA", $sformatf("addr=%08h (beat %0d lane %0d) read %02h, expected one of {%s} : %s",
                                       byte_addr, i, b, got, exp_s, r.convert2string()))
      end
    end
  endfunction

  // ===========================================================================
  // Expected CSR values for sequences that check them at quiet points
  // ===========================================================================
  function bit [31:0] exp_status();
    return {30'd0, exp_decerr_seen, exp_slverr_seen};
  endfunction

  // ===========================================================================
  // End of test
  // ===========================================================================
  function void check_phase(uvm_phase phase);
    if (inflight_wr.size() > 0)
      `uvm_error("SB_EOT", $sformatf("%0d write bursts never got a B response", inflight_wr.size()))
    if (pending_rd.size() > 0)
      `uvm_error("SB_EOT", $sformatf("%0d reads could not be checked (blocked by open writes)", pending_rd.size()))
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("SB", $sformatf({"\n---------------- SCOREBOARD ----------------\n",
                               "  write bursts      : %0d\n  read bursts       : %0d\n",
                               "  error responses   : %0d\n  bytes checked     : %0d\n",
                               "  ambiguous (R/W)   : %0d\n  unknown (no ref)  : %0d\n",
                               "  MISMATCHES        : %0d\n",
                               "--------------------------------------------"},
                              n_wr, n_rd, n_err, n_bytes_checked, n_bytes_ambiguous,
                              n_bytes_unknown, n_mismatch), UVM_NONE)
    if (n_wr + n_rd == 0)
      `uvm_error("SB_EMPTY", "Scoreboard saw no traffic - the test checked nothing")
  endfunction

endclass : axi4_scoreboard
