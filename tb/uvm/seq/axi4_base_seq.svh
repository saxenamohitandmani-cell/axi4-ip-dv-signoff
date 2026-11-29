// =============================================================================
// axi4_base_seq.svh - base class for every sequence
//
// Provides
//   * handles: env cfg, knobs, register model, scoreboard
//   * a RESPONSE HANDLER, so a sequence can fire many bursts without waiting
//     (pipelined driver) and still block on specific ones when it needs data
//   * helpers: send_nb(), send_b(), wait_all(), rand_mem_item(), write/read
// =============================================================================
class axi4_base_seq extends uvm_sequence #(axi4_seq_item);
  `uvm_object_utils(axi4_base_seq)

  axi4_env_cfg        cfg;
  axi4_knobs          knobs;
  axi4_mem_reg_block  ral;
  axi4_scoreboard     sb;

  protected axi4_seq_item rsp_store[int];
  protected bit           rsp_wanted[int];
  protected event         rsp_ev;
  int unsigned            n_sent, n_rsp;

  function new(string name = "axi4_base_seq");
    super.new(name);
    use_response_handler(1);
  endfunction

  virtual task pre_body();
    get_handles();
  endtask

  function void get_handles();
    if (cfg == null && !uvm_config_db#(axi4_env_cfg)::get(m_sequencer, "", "env_cfg", cfg))
      `uvm_fatal("SEQ", "env_cfg not found")
    if (knobs == null && !uvm_config_db#(axi4_knobs)::get(m_sequencer, "", "knobs", knobs))
      knobs = axi4_knobs::type_id::create("knobs");
    void'(uvm_config_db#(axi4_mem_reg_block)::get(m_sequencer, "", "ral", ral));
    void'(uvm_config_db#(axi4_scoreboard)::get(m_sequencer, "", "sb", sb));
  endfunction

  // ---------------------------------------------------------------------------
  // Response plumbing
  // ---------------------------------------------------------------------------
  virtual function void response_handler(uvm_sequence_item response);
    axi4_seq_item r;
    if (!$cast(r, response)) `uvm_fatal("SEQ", "unexpected response type")
    n_rsp++;
    if (rsp_wanted.exists(r.get_transaction_id())) begin
      rsp_store[r.get_transaction_id()] = r;
      rsp_wanted.delete(r.get_transaction_id());
    end
    -> rsp_ev;
  endfunction

  // fire and forget
  task send_nb(axi4_seq_item it);
    start_item(it);
    finish_item(it);
    n_sent++;
  endtask

  // send and wait for this burst's response
  task send_b(axi4_seq_item it, output axi4_seq_item rsp);
    int tid;
    start_item(it);
    finish_item(it);
    n_sent++;
    tid = it.get_transaction_id();
    rsp_wanted[tid] = 1;
    while (!rsp_store.exists(tid)) @rsp_ev;
    rsp = rsp_store[tid];
    rsp_store.delete(tid);
  endtask

  // wait until every burst this sequence sent has completed
  task wait_all();
    while (n_rsp < n_sent) @rsp_ev;
  endtask

  // ---------------------------------------------------------------------------
  // Item factories
  // ---------------------------------------------------------------------------
  function axi4_seq_item new_item(string name = "it");
    axi4_seq_item it = axi4_seq_item::type_id::create(name);
    it.max_delay = knobs.max_delay;
    return it;
  endfunction

  // A random LEGAL memory burst shaped by the knobs
  function axi4_seq_item rand_mem_item(int dir = -1);
    axi4_seq_item it    = new_item("rnd");
    bit unal   = ($urandom_range(99) < knobs.unaligned_pct);
    bit rstrb  = ($urandom_range(99) < knobs.rand_strb_pct);
    bit wfirst = ($urandom_range(99) < knobs.w_first_pct);
    bit hot    = ($urandom_range(99) < knobs.hot_pct);
    int unsigned mem_top = cfg.mem_bytes - 1;
    if (!it.randomize() with {
          addr <= local::mem_top;
          local::hot -> addr inside {[32'h100 : 32'h1FF]};
          (local::dir == 0) -> dir == AXI4_READ;
          (local::dir == 1) -> dir == AXI4_WRITE;
          (local::dir <  0) -> dir dist {AXI4_WRITE := local::knobs.wr_pct, AXI4_READ := 100 - local::knobs.wr_pct};
          burst dist {AXI4_FIXED := local::knobs.w_fixed, AXI4_INCR := local::knobs.w_incr, AXI4_WRAP := local::knobs.w_wrap};
          size  dist {3'd0 := local::knobs.w_size0, 3'd1 := local::knobs.w_size1, 3'd2 := local::knobs.w_size2};
          len   dist {8'd0 := local::knobs.w_len_1, [8'd1:8'd3] := local::knobs.w_len_2_4,
                      [8'd4:8'd15] := local::knobs.w_len_5_16, [8'd16:8'd63] := local::knobs.w_len_17_64,
                      [8'd64:8'd255] := local::knobs.w_len_65_256};
          (burst == AXI4_INCR && !local::unal) -> (addr & ((32'd1 << size) - 32'd1)) == 32'd0;
          id <= local::knobs.id_max;
          rand_strb == local::rstrb;
          w_first   == local::wfirst;
        })
      `uvm_fatal("RAND", "rand_mem_item: randomization failed (conflicting knobs?)")
    return it;
  endfunction

  // A directed burst; data random unless given
  function axi4_seq_item make_item(axi4_dir_e dir, bit [31:0] addr, bit [7:0] len, bit [2:0] size,
                                   axi4_burst_e burst, bit legal = 1, bit [AXI4_ID_W-1:0] id = 0);
    axi4_seq_item it = new_item("dir");
    it.legal = legal;
    if (!it.randomize() with {
          dir   == local::dir;
          addr  == local::addr;
          len   == local::len;
          size  == local::size;
          burst == local::burst;
          id    == local::id;
          rand_strb == 0;
        })
      `uvm_fatal("RAND", $sformatf("make_item failed: %s addr=%h len=%0d size=%0d %s legal=%0d",
                                   dir.name(), addr, len, size, burst.name(), legal))
    return it;
  endfunction

  task write_burst(bit [31:0] addr, bit [7:0] len, bit [2:0] size, axi4_burst_e burst,
                   output axi4_seq_item rsp, input bit legal = 1);
    send_b(make_item(AXI4_WRITE, addr, len, size, burst, legal), rsp);
  endtask

  task read_burst(bit [31:0] addr, bit [7:0] len, bit [2:0] size, axi4_burst_e burst,
                  output axi4_seq_item rsp, input bit legal = 1);
    send_b(make_item(AXI4_READ, addr, len, size, burst, legal), rsp);
  endtask

  // Toggle the protocol checker's master-legality rules (illegal-stimulus tests)
  function void set_master_legality_checks(bit on);
    cfg.agent_cfg.vif.chk_master_legal = on;
    `uvm_info("SEQ", $sformatf("protocol checker master-legality rules %s", on ? "ON" : "OFF"), UVM_MEDIUM)
  endfunction

endclass : axi4_base_seq
