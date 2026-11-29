// =============================================================================
// axi4_seqs.svh - sequence library
//
//   axi4_wr_rd_check_seq   directed write -> read-back pairs (smoke)
//   axi4_rand_seq          knob-driven random legal traffic (the workhorse)
//   axi4_corner_seq        directed corner cases from the verification plan
//   axi4_err_seq           one of every error cause, read and write
//   axi4_outstanding_seq   fill the AW/AR FIFOs (outstanding depth)
//   axi4_wr_protect_seq    CTRL.WR_PROTECT behaviour
//   axi4_csr_basic_seq     ID / SCRATCH via the register model
//   axi4_csr_counters_seq  WR_CNT / RD_CNT / STATUS against the scoreboard
// =============================================================================

// -----------------------------------------------------------------------------
class axi4_wr_rd_check_seq extends axi4_base_seq;
  `uvm_object_utils(axi4_wr_rd_check_seq)
  int unsigned num_pairs = 20;
  function new(string name = "axi4_wr_rd_check_seq"); super.new(name); endfunction

  virtual task body();
    repeat (num_pairs) begin
      axi4_seq_item w = rand_mem_item(1), r, rsp;
      send_b(w, rsp);
      r = make_item(AXI4_READ, w.addr, w.len, w.size, w.burst, 1, w.id);
      send_b(r, rsp);   // the scoreboard compares the data
    end
  endtask
endclass

// -----------------------------------------------------------------------------
class axi4_rand_seq extends axi4_base_seq;
  `uvm_object_utils(axi4_rand_seq)
  int unsigned num_txn = 0;    // 0 -> knobs.num_txn
  function new(string name = "axi4_rand_seq"); super.new(name); endfunction

  virtual task body();
    int unsigned n = (num_txn != 0) ? num_txn : knobs.num_txn;
    `uvm_info("SEQ", $sformatf("axi4_rand_seq: %0d bursts, knobs: %s", n, knobs.convert2string()), UVM_LOW)
    repeat (n) send_nb(rand_mem_item());
    wait_all();
  endtask
endclass

// -----------------------------------------------------------------------------
class axi4_corner_seq extends axi4_base_seq;
  `uvm_object_utils(axi4_corner_seq)
  function new(string name = "axi4_corner_seq"); super.new(name); endfunction

  virtual task body();
    axi4_seq_item rsp, it;
    int unsigned top = cfg.mem_bytes;

    // VP-LEN-MAX: 256-beat INCR, write then read
    write_burst(32'h0, 8'd255, 3'd2, AXI4_INCR, rsp);
    read_burst (32'h0, 8'd255, 3'd2, AXI4_INCR, rsp);

    // VP-ADDR-4K: INCR ending exactly on the 4 KB boundary / last memory byte
    write_burst(top - 64, 8'd15, 3'd2, AXI4_INCR, rsp);
    read_burst (top - 64, 8'd15, 3'd2, AXI4_INCR, rsp);
    write_burst(top - 1,  8'd0,  3'd0, AXI4_INCR, rsp);
    read_burst (top - 4,  8'd0,  3'd2, AXI4_INCR, rsp);

    // VP-BURST-WRAP: every length, starting on the LAST beat of the window
    for (int k = 0; k < 4; k++) begin
      bit [7:0]  l   = 8'((2 << k) - 1);          // 1, 3, 7, 15
      bit [31:0] win = (32'(l) + 1) * 4;
      write_burst(32'h800 + win - 4, l, 3'd2, AXI4_WRAP, rsp);
      read_burst (32'h800,           l, 3'd2, AXI4_INCR, rsp);
      write_burst(32'h900 + 2,       l, 3'd1, AXI4_WRAP, rsp);   // halfword wrap
      read_burst (32'h900 + 2,       l, 3'd1, AXI4_WRAP, rsp);
    end

    // VP-BURST-FIXED: 16-beat FIXED to one address (last beat wins)
    write_burst(32'hA00, 8'd15, 3'd2, AXI4_FIXED, rsp);
    read_burst (32'hA00, 8'd3,  3'd2, AXI4_FIXED, rsp);

    // VP-ADDR-UNAL: unaligned INCR starts at every byte offset and size
    for (int sz = 0; sz < 3; sz++)
      for (int off = 0; off < 4; off++) begin
        write_burst(32'hB00 + sz * 16 + off, 8'd4, 3'(sz), AXI4_INCR, rsp);
        read_burst (32'hB00 + sz * 16,       8'd4, 3'd2,   AXI4_INCR, rsp);
      end

    // VP-STRB-ZERO: a beat with no strobes must not modify memory
    it = make_item(AXI4_WRITE, 32'hC00, 8'd1, 3'd2, AXI4_INCR);
    it.strb[0] = 4'h0;
    send_b(it, rsp);
    read_burst(32'hC00, 8'd1, 3'd2, AXI4_INCR, rsp);

    // VP-ID: minimum and maximum IDs
    send_b(make_item(AXI4_WRITE, 32'hD00, 8'd0, 3'd2, AXI4_INCR, 1, '0), rsp);
    send_b(make_item(AXI4_READ,  32'hD00, 8'd0, 3'd2, AXI4_INCR, 1, '1), rsp);
  endtask
endclass

// -----------------------------------------------------------------------------
class axi4_err_seq extends axi4_base_seq;
  `uvm_object_utils(axi4_err_seq)
  function new(string name = "axi4_err_seq"); super.new(name); endfunction

  virtual task body();
    axi4_seq_item rsp;
    bit [31:0] csr = cfg.csr_base;
    for (int d = 0; d < 2; d++) begin
      axi4_dir_e dir = d ? AXI4_WRITE : AXI4_READ;
      // Legal AXI, but the slave must reject them (checker stays ON)
      send_b(make_item(dir, cfg.mem_bytes,        8'd3, 3'd2, AXI4_INCR), rsp);    // DECERR hole
      send_b(make_item(dir, 32'hFFFF_F000,        8'd1, 3'd2, AXI4_INCR), rsp);    // DECERR high
      send_b(make_item(dir, csr | 12'h000,        8'd1, 3'd2, AXI4_INCR), rsp);    // CSR burst
      send_b(make_item(dir, csr | 12'h004,        8'd0, 3'd1, AXI4_INCR), rsp);    // CSR narrow
      send_b(make_item(dir, csr | 12'h080,        8'd0, 3'd2, AXI4_INCR), rsp);    // CSR unmapped
      // Protocol-ILLEGAL requests (checker master rules OFF)
      set_master_legality_checks(0);
      send_b(make_item(dir, 32'h100, 8'd1, 3'd2, AXI4_BURST_RSVD, 0), rsp);        // reserved burst
      send_b(make_item(dir, 32'h100, 8'd0, 3'd3, AXI4_INCR,       0), rsp);        // 8-byte beat
      send_b(make_item(dir, 32'h100, 8'd2, 3'd2, AXI4_WRAP,       0), rsp);        // WRAP x3
      send_b(make_item(dir, 32'h102, 8'd3, 3'd2, AXI4_WRAP,       0), rsp);        // WRAP unaligned
      set_master_legality_checks(1);
    end
  endtask
endclass

// -----------------------------------------------------------------------------
class axi4_outstanding_seq extends axi4_base_seq;
  `uvm_object_utils(axi4_outstanding_seq)
  int unsigned rounds = 8;
  function new(string name = "axi4_outstanding_seq"); super.new(name); endfunction

  virtual task body();
    repeat (rounds) begin
      // Many address phases back-to-back; W data late -> AW FIFO fills up
      for (int i = 0; i < cfg.outstanding + 3; i++) begin
        axi4_seq_item w = make_item(AXI4_WRITE, 32'h400 + i * 64, 8'd7, 3'd2, AXI4_INCR, 1, i);
        w.addr_delay = 0;
        w.w_first    = 0;
        foreach (w.beat_delay[b]) w.beat_delay[b] = (b == 0) ? 6 : 0;
        send_nb(w);
      end
      for (int i = 0; i < cfg.outstanding + 3; i++) begin
        axi4_seq_item r = make_item(AXI4_READ, 32'h400 + i * 64, 8'd7, 3'd2, AXI4_INCR, 1, i);
        r.addr_delay = 0;
        send_nb(r);
      end
      wait_all();
    end
  endtask
endclass

// -----------------------------------------------------------------------------
class axi4_wr_protect_seq extends axi4_base_seq;
  `uvm_object_utils(axi4_wr_protect_seq)
  function new(string name = "axi4_wr_protect_seq"); super.new(name); endfunction

  virtual task body();
    uvm_status_e status;
    axi4_seq_item rsp;
    // a known pattern first
    write_burst(32'h300, 8'd7, 3'd2, AXI4_INCR, rsp);
    ral.ctrl.wr_protect.set(1);
    ral.ctrl.update(status);
    if (status != UVM_IS_OK) `uvm_error("SEQ", "CTRL write failed")
    // writes must now fail with SLVERR and leave memory unchanged
    repeat (20) send_nb(rand_mem_item(1));
    repeat (10) send_nb(rand_mem_item(0));
    wait_all();
    read_burst(32'h300, 8'd7, 3'd2, AXI4_INCR, rsp);   // scoreboard: old data
    ral.ctrl.wr_protect.set(0);
    ral.ctrl.update(status);
    repeat (10) send_nb(rand_mem_item(1));
    wait_all();
  endtask
endclass

// -----------------------------------------------------------------------------
class axi4_csr_basic_seq extends axi4_base_seq;
  `uvm_object_utils(axi4_csr_basic_seq)
  function new(string name = "axi4_csr_basic_seq"); super.new(name); endfunction

  virtual task body();
    uvm_status_e   status;
    uvm_reg_data_t val;
    ral.id.mirror(status, UVM_CHECK);
    repeat (8) begin
      void'(ral.scratch.randomize());
      ral.scratch.update(status);
      ral.scratch.mirror(status, UVM_CHECK);
    end
    // byte-enable writes straight on the bus (RAL predictor follows them)
    for (int b = 0; b < 4; b++) begin
      axi4_seq_item it = make_item(AXI4_WRITE, cfg.csr_base | CSR_OFF_SCRATCH, 8'd0, 3'd2, AXI4_INCR), rsp;
      it.strb[0] = 4'b0001 << b;
      send_b(it, rsp);
      ral.scratch.mirror(status, UVM_CHECK);
    end
    ral.ctrl.mirror(status, UVM_CHECK);
    ral.wr_cnt.read(status, val);
    ral.rd_cnt.read(status, val);
  endtask
endclass

// -----------------------------------------------------------------------------
class axi4_csr_counters_seq extends axi4_base_seq;
  `uvm_object_utils(axi4_csr_counters_seq)
  int unsigned bursts = 30;
  function new(string name = "axi4_csr_counters_seq"); super.new(name); endfunction

  task check_reg(uvm_reg r, bit [31:0] exp, string what);
    uvm_status_e   status;
    uvm_reg_data_t val;
    r.read(status, val);
    if (status != UVM_IS_OK || val[31:0] !== exp)
      `uvm_error("CSR_CHK", $sformatf("%s = %0h, expected %0h (status %s)", what, val, exp, status.name()))
    else
      `uvm_info("CSR_CHK", $sformatf("%s = %0h as expected", what, val), UVM_MEDIUM)
  endtask

  virtual task body();
    uvm_status_e status;
    axi4_seq_item rsp;
    if (sb == null) `uvm_fatal("SEQ", "scoreboard handle needed")
    // clear counters and sticky flags
    ral.ctrl.write(status, 32'h2);
    ral.status.write(status, 32'h3);
    check_reg(ral.wr_cnt, 0, "WR_CNT after CNT_CLR");
    check_reg(ral.rd_cnt, 0, "RD_CNT after CNT_CLR");
    check_reg(ral.status, 0, "STATUS after W1C");
    // traffic, then compare with the scoreboard's model
    repeat (bursts) send_nb(rand_mem_item());
    wait_all();
    check_reg(ral.wr_cnt, sb.exp_wr_cnt, "WR_CNT");
    check_reg(ral.rd_cnt, sb.exp_rd_cnt, "RD_CNT");
    // sticky error flags
    send_b(make_item(AXI4_READ, cfg.mem_bytes, 8'd0, 3'd2, AXI4_INCR), rsp);              // DECERR
    check_reg(ral.status, sb.exp_status(), "STATUS after DECERR");
    send_b(make_item(AXI4_READ, cfg.csr_base | 12'h0F0, 8'd0, 3'd2, AXI4_INCR), rsp);     // SLVERR
    check_reg(ral.status, sb.exp_status(), "STATUS after SLVERR");
    ral.status.write(status, 32'h1);
    check_reg(ral.status, sb.exp_status(), "STATUS after W1C bit0");
    ral.status.write(status, 32'h2);
    check_reg(ral.status, sb.exp_status(), "STATUS after W1C bit1");
    // CNT_CLR + WR_PROTECT together
    ral.ctrl.write(status, 32'h3);
    check_reg(ral.ctrl, 32'h1, "CTRL (CNT_CLR self-clears)");
    ral.ctrl.write(status, 32'h0);
  endtask
endclass
