// =============================================================================
// axi4_coverage.svh - functional coverage model
//
// Every covergroup maps to rows of the verification plan (vplan/vplan.csv,
// column "coverage"). Sign-off requires 100% of these (minus documented
// waivers) - see docs/06 and docs/10.
//
//   cg_legal      shape of LEGAL bursts      (VP-BURST-*, VP-SIZE-*, VP-LEN-*)
//   cg_addr       address corner cases       (VP-ADDR-*)
//   cg_err        every error cause          (VP-ERR-*)
//   cg_strb       write strobe patterns      (VP-STRB-*)
//   cg_timing     back-pressure / ordering   (VP-FLOW-*)
//   cg_csr        register accesses          (VP-CSR-*)
// =============================================================================
class axi4_coverage extends uvm_subscriber #(axi4_seq_item);
  `uvm_component_utils(axi4_coverage)

  axi4_env_cfg cfg;
  bit          wr_protect_shadow;   // tracks CTRL.WR_PROTECT like the scoreboard

  // ---------------------------------------------------------------------------
  covergroup cg_legal with function sample(axi4_seq_item t);
    option.per_instance = 1;
    option.name = "cg_legal";
    cp_dir:   coverpoint t.dir;
    cp_burst: coverpoint t.burst {
      bins fixed = {AXI4_FIXED};
      bins incr  = {AXI4_INCR};
      bins wrap  = {AXI4_WRAP};
      ignore_bins rsvd = {AXI4_BURST_RSVD};
    }
    cp_size: coverpoint t.size {
      bins b1 = {0}; bins b2 = {1}; bins b4 = {2};
      ignore_bins too_wide = {[3:7]};
    }
    cp_len: coverpoint t.len {
      bins len1      = {0};
      bins len2      = {1};
      bins len4      = {3};
      bins len8      = {7};
      bins len16     = {15};
      bins len_other = {2, [4:6], [8:14]};
      bins len17_64  = {[16:63]};
      bins len65_255 = {[64:254]};
      bins len256    = {255};
    }
    cp_id: coverpoint t.id;
    x_dir_burst_size: cross cp_dir, cp_burst, cp_size;
    x_burst_len: cross cp_burst, cp_len {
      // WRAP only exists for 2/4/8/16 beats, FIXED for <= 16 beats
      ignore_bins wrap_illegal  = binsof(cp_burst.wrap) &&
                                  (binsof(cp_len.len1) || binsof(cp_len.len_other) ||
                                   binsof(cp_len.len17_64) || binsof(cp_len.len65_255) || binsof(cp_len.len256));
      ignore_bins fixed_illegal = binsof(cp_burst.fixed) &&
                                  (binsof(cp_len.len17_64) || binsof(cp_len.len65_255) || binsof(cp_len.len256));
    }
    x_dir_len: cross cp_dir, cp_len;
  endgroup

  // ---------------------------------------------------------------------------
  covergroup cg_addr with function sample(axi4_seq_item t, bit unaligned, int unsigned wrap_pos,
                                          bit ends_4k, bit low_end, bit high_end);
    option.per_instance = 1;
    option.name = "cg_addr";
    cp_dir:       coverpoint t.dir;
    cp_unaligned: coverpoint unaligned iff (t.burst == AXI4_INCR) { bins aligned = {0}; bins unaligned = {1}; }
    cp_offset:    coverpoint t.addr[1:0] iff (t.burst == AXI4_INCR && t.size == 0);
    cp_wrap_pos:  coverpoint wrap_pos iff (t.burst == AXI4_WRAP) {
      bins at_boundary = {0};          // no actual wrap
      bins mid         = {[1:14]};
      bins last_beat   = {15};          // start on the last beat of the window
    }
    cp_ends_4k:   coverpoint ends_4k  { bins no = {0}; bins yes = {1}; }
    cp_low:       coverpoint low_end  { bins yes = {1}; }
    cp_high:      coverpoint high_end { bins yes = {1}; }
    x_dir_unal:   cross cp_dir, cp_unaligned;
    x_dir_wrap:   cross cp_dir, cp_wrap_pos;
  endgroup

  // ---------------------------------------------------------------------------
  covergroup cg_err with function sample(axi4_seq_item t, axi4_cause_e cause);
    option.per_instance = 1;
    option.name = "cg_err";
    cp_dir:   coverpoint t.dir;
    cp_cause: coverpoint cause;
    x_dir_cause: cross cp_dir, cp_cause {
      ignore_bins rd_protect = binsof(cp_dir) intersect {AXI4_READ} && binsof(cp_cause) intersect {CAUSE_WR_PROTECT};
    }
  endgroup

  // ---------------------------------------------------------------------------
  covergroup cg_strb with function sample(bit [3:0] s, bit [2:0] size);
    option.per_instance = 1;
    option.name = "cg_strb";
    cp_strb: coverpoint s {
      bins none     = {4'h0};
      bins byte_[]  = {4'h1, 4'h2, 4'h4, 4'h8};
      bins half[]   = {4'h3, 4'hC};
      bins full     = {4'hF};
      bins sparse   = {4'h5, 4'h6, 4'h7, 4'h9, 4'hA, 4'hB, 4'hD, 4'hE};
    }
    cp_size: coverpoint size { bins b1 = {0}; bins b2 = {1}; bins b4 = {2}; ignore_bins w = {[3:7]}; }
  endgroup

  // ---------------------------------------------------------------------------
  covergroup cg_timing with function sample(axi4_seq_item t);
    option.per_instance = 1;
    option.name = "cg_timing";
    cp_dir:         coverpoint t.dir;
    cp_addr_wait:   coverpoint t.addr_wait   { bins none = {0}; bins short_ = {[1:3]}; bins long_ = {[4:$]}; }
    cp_resp_stall:  coverpoint t.resp_stall  { bins none = {0}; bins short_ = {[1:3]}; bins long_ = {[4:$]}; }
    cp_outstanding: coverpoint t.outstanding { bins o[] = {[0:4]}; bins over = {[5:$]}; }
    cp_w_first:     coverpoint t.w_before_aw iff (t.dir == AXI4_WRITE) { bins no = {0}; bins yes = {1}; }
    cp_overlap:     coverpoint t.overlapped  { bins no = {0}; bins yes = {1}; }
    x_dir_stall:    cross cp_dir, cp_resp_stall;
    x_dir_outst:    cross cp_dir, cp_outstanding;
    x_dir_wait:     cross cp_dir, cp_addr_wait;
  endgroup

  // ---------------------------------------------------------------------------
  covergroup cg_csr with function sample(axi4_seq_item t, bit [31:0] wdata);
    option.per_instance = 1;
    option.name = "cg_csr";
    cp_dir: coverpoint t.dir;
    cp_reg: coverpoint t.addr[11:0] {
      bins id      = {CSR_OFF_ID};
      bins ctrl    = {CSR_OFF_CTRL};
      bins status  = {CSR_OFF_STATUS};
      bins wr_cnt  = {CSR_OFF_WR_CNT};
      bins rd_cnt  = {CSR_OFF_RD_CNT};
      bins scratch = {CSR_OFF_SCRATCH};
    }
    x_dir_reg: cross cp_dir, cp_reg;
    cp_ctrl_wr: coverpoint wdata[1:0] iff (t.dir == AXI4_WRITE && t.addr[11:0] == CSR_OFF_CTRL) {
      bins protect_off = {2'b00}; bins protect_on = {2'b01};
      bins clear       = {2'b10}; bins clear_and_protect = {2'b11};
    }
    cp_status_w1c: coverpoint wdata[1:0] iff (t.dir == AXI4_WRITE && t.addr[11:0] == CSR_OFF_STATUS) {
      bins clr_slverr = {2'b01}; bins clr_decerr = {2'b10}; bins clr_both = {2'b11};
    }
  endgroup

  // ---------------------------------------------------------------------------
  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg_legal  = new();
    cg_addr   = new();
    cg_err    = new();
    cg_strb   = new();
    cg_timing = new();
    cg_csr    = new();
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (cfg == null && !uvm_config_db#(axi4_env_cfg)::get(this, "", "env_cfg", cfg))
      `uvm_fatal("NOCFG", "axi4_env_cfg not set")
  endfunction

  function void write(axi4_seq_item t);
    axi4_cause_e cause = axi4_expected_cause(cfg, t, wr_protect_shadow);
    cg_err.sample(t, cause);
    cg_timing.sample(t);

    if (cause == CAUSE_NONE && axi4_in_mem(cfg, t.addr)) begin
      int unsigned nb       = 1 << t.size;
      int unsigned total    = nb * (int'(t.len) + 1);
      int unsigned wrap_pos = (t.burst == AXI4_WRAP) ? ((t.addr % total) / nb) : 0;
      bit [31:0]   last_b   = (t.burst == AXI4_INCR) ? ((t.addr / nb) * nb + total - 1) : t.addr;
      bit          ends_4k  = (t.burst == AXI4_INCR) && (last_b[11:0] == 12'hFFF);
      bit          low_end  = (t.addr < 64);
      bit          high_end = (last_b >= cfg.mem_bytes - 64);
      cg_legal.sample(t);
      cg_addr.sample(t, (t.addr % nb) != 0, wrap_pos, ends_4k, low_end, high_end);
      if (t.dir == AXI4_WRITE) foreach (t.strb[i]) cg_strb.sample(t.strb[i], t.size);
    end

    if (cause == CAUSE_NONE && axi4_in_csr(cfg, t.addr)) begin
      cg_csr.sample(t, (t.dir == AXI4_WRITE) ? t.data[0] : 32'd0);
      if (t.dir == AXI4_WRITE && t.addr[11:0] == CSR_OFF_CTRL && t.strb[0][0])
        wr_protect_shadow = t.data[0][0];
    end
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf({"\n---------------- FUNCTIONAL COVERAGE ----------------\n",
                                "  cg_legal  %6.2f%%\n  cg_addr   %6.2f%%\n  cg_err    %6.2f%%\n",
                                "  cg_strb   %6.2f%%\n  cg_timing %6.2f%%\n  cg_csr    %6.2f%%\n",
                                "-----------------------------------------------------"},
                               cg_legal.get_inst_coverage(), cg_addr.get_inst_coverage(),
                               cg_err.get_inst_coverage(), cg_strb.get_inst_coverage(),
                               cg_timing.get_inst_coverage(), cg_csr.get_inst_coverage()), UVM_NONE)
  endfunction

endclass : axi4_coverage
