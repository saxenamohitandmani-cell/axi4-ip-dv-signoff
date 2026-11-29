// =============================================================================
// tb_smoke.sv - directed, self-checking, NON-UVM smoke test
//
// Purpose
//   * Fast sanity check of the RTL that runs on ANY simulator
//     (Questa, Verilator --timing, Icarus is not supported due to SV usage).
//   * The first thing you run after touching the RTL ("did I break it?").
//   * Gate for CI (see .github/workflows/ci.yml).
//
// It is intentionally simple: blocking tasks, one TB reference memory,
// fixed scenarios. Real verification happens in the UVM environment.
//
// Run:  make smoke            (Verilator)
//       make smoke SIM=questa (Questa)
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_smoke;

  localparam int ID_W        = 4;
  localparam int MEM_ADDR_W  = 12;
  localparam int OUTSTANDING = 4;
  localparam logic [31:0] CSR_BASE = 32'h0001_0000;

  localparam logic [1:0] FIXED = 2'b00, INCR = 2'b01, WRAP = 2'b10;
  localparam logic [1:0] OKAY = 2'b00, SLVERR = 2'b10, DECERR = 2'b11;

  // ---------------------------------------------------------------------------
  // Clock / reset
  // ---------------------------------------------------------------------------
  logic aclk = 1'b0;
  logic aresetn = 1'b0;
  always #5 aclk = ~aclk;

  // ---------------------------------------------------------------------------
  // AXI signals
  // ---------------------------------------------------------------------------
  logic [ID_W-1:0] awid,  arid,  bid,  rid;
  logic [31:0]     awaddr, araddr, wdata, rdata;
  logic [7:0]      awlen, arlen;
  logic [2:0]      awsize, arsize;
  logic [1:0]      awburst, arburst, bresp, rresp;
  logic [3:0]      wstrb;
  logic            awvalid, awready, wvalid, wready, wlast, bvalid, bready;
  logic            arvalid, arready, rvalid, rready, rlast;

  axi4_mem_slave #(
    .ID_W(ID_W), .MEM_ADDR_W(MEM_ADDR_W), .OUTSTANDING(OUTSTANDING), .CSR_BASE(CSR_BASE)
  ) dut (
    .aclk(aclk), .aresetn(aresetn),
    .s_axi_awid(awid), .s_axi_awaddr(awaddr), .s_axi_awlen(awlen), .s_axi_awsize(awsize),
    .s_axi_awburst(awburst), .s_axi_awlock(1'b0), .s_axi_awcache(4'h0), .s_axi_awprot(3'h0),
    .s_axi_awqos(4'h0), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
    .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wlast(wlast), .s_axi_wvalid(wvalid),
    .s_axi_wready(wready),
    .s_axi_bid(bid), .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
    .s_axi_arid(arid), .s_axi_araddr(araddr), .s_axi_arlen(arlen), .s_axi_arsize(arsize),
    .s_axi_arburst(arburst), .s_axi_arlock(1'b0), .s_axi_arcache(4'h0), .s_axi_arprot(3'h0),
    .s_axi_arqos(4'h0), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
    .s_axi_rid(rid), .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rlast(rlast),
    .s_axi_rvalid(rvalid), .s_axi_rready(rready)
  );

  // Protocol checker bound to the DUT ports (same checker the UVM env uses)
  logic chk_master_legal = 1'b1;   // turned off while injecting illegal bursts

  axi4_protocol_checker #(.ID_W(ID_W), .MAX_WAIT(64)) u_proto_chk (
    .aclk(aclk), .aresetn(aresetn), .chk_master_legal(chk_master_legal),
    .awid(awid), .awaddr(awaddr), .awlen(awlen), .awsize(awsize), .awburst(awburst),
    .awvalid(awvalid), .awready(awready),
    .wdata(wdata), .wstrb(wstrb), .wlast(wlast), .wvalid(wvalid), .wready(wready),
    .bid(bid), .bresp(bresp), .bvalid(bvalid), .bready(bready),
    .arid(arid), .araddr(araddr), .arlen(arlen), .arsize(arsize), .arburst(arburst),
    .arvalid(arvalid), .arready(arready),
    .rid(rid), .rdata(rdata), .rresp(rresp), .rlast(rlast), .rvalid(rvalid), .rready(rready)
  );

  // ---------------------------------------------------------------------------
  // Scoreboard state
  // ---------------------------------------------------------------------------
  byte unsigned ref_mem [int unsigned];   // byte address -> value (sparse)
  int errors = 0;
  int checks = 0;
  int unsigned seed = 1;

  function automatic int unsigned rnd(int unsigned max_v);  // 0..max_v
    seed = seed * 1103515245 + 12345;
    return (seed >> 8) % (max_v + 1);
  endfunction

  task automatic fail(string msg);
    errors++;
    $display("[%0t] ERROR: %s", $time, msg);
  endtask

  // Independent re-implementation of the AXI address sequence (NOT the RTL pkg)
  function automatic logic [31:0] beat_addr(logic [31:0] start, logic [1:0] burst,
                                            logic [2:0] size, logic [7:0] len, int n);
    int unsigned nb   = 1 << size;
    int unsigned base = start & ~(nb - 1);
    int unsigned wsz  = nb * (len + 1);
    if (n == 0 || burst == FIXED) return start;
    if (burst == INCR) return base + n * nb;
    return (start & ~(wsz - 1)) + ((start - (start & ~(wsz - 1)) + n * nb) % wsz);
  endfunction

  // ---------------------------------------------------------------------------
  // Channel tasks
  //
  // RACE-FREE TIMING RULE used by this TB (read docs/08, "TB races"):
  //   * The DUT only changes its outputs at posedge.
  //   * The TB only drives / samples at negedge (+1 ns).
  //   => what the TB samples is exactly what the DUT sees at the next posedge.
  // Sampling DUT outputs immediately after @(posedge) is a race: simulators
  // may resume the TB before OR after the flops update (Verilator does after,
  // the first version of this TB failed AXI_R_STABLE because of it).
  // The UVM environment solves the same problem with clocking blocks.
  // ---------------------------------------------------------------------------
  task automatic send_aw(logic [ID_W-1:0] id, logic [31:0] addr, logic [7:0] len,
                         logic [2:0] size, logic [1:0] burst);
    @(negedge aclk);
    awid = id; awaddr = addr; awlen = len; awsize = size; awburst = burst;
    awvalid = 1'b1;
    #1;
    while (!awready) begin @(negedge aclk); #1; end
    @(posedge aclk);                                // handshake edge
    #1 awvalid = 1'b0;
  endtask

  task automatic send_w(logic [31:0] data[$], logic [3:0] strb[$]);
    foreach (data[i]) begin
      repeat (rnd(1)) @(negedge aclk);              // random W gaps
      @(negedge aclk);
      wdata = data[i]; wstrb = strb[i]; wlast = (i == data.size() - 1);
      wvalid = 1'b1;
      #1;
      while (!wready) begin @(negedge aclk); #1; end
      @(posedge aclk);
      #1 wvalid = 1'b0;
    end
  endtask

  task automatic recv_b(logic [ID_W-1:0] exp_id, logic [1:0] exp_resp);
    repeat (rnd(2)) @(negedge aclk);                // random B back-pressure
    @(negedge aclk);
    bready = 1'b1;
    #1;
    while (!bvalid) begin @(negedge aclk); #1; end
    checks++;
    if (bid !== exp_id)     fail($sformatf("BID %0h expected %0h", bid, exp_id));
    if (bresp !== exp_resp) fail($sformatf("BRESP %0b expected %0b", bresp, exp_resp));
    @(posedge aclk);
    #1 bready = 1'b0;
  endtask

  task automatic send_ar(logic [ID_W-1:0] id, logic [31:0] addr, logic [7:0] len,
                         logic [2:0] size, logic [1:0] burst);
    @(negedge aclk);
    arid = id; araddr = addr; arlen = len; arsize = size; arburst = burst;
    arvalid = 1'b1;
    #1;
    while (!arready) begin @(negedge aclk); #1; end
    @(posedge aclk);
    #1 arvalid = 1'b0;
  endtask

  task automatic recv_r(logic [ID_W-1:0] exp_id, logic [7:0] len, logic [1:0] exp_resp,
                        output logic [31:0] data[$]);
    data.delete();
    for (int i = 0; i <= len; i++) begin
      repeat (rnd(2)) @(negedge aclk);              // random R back-pressure
      @(negedge aclk);
      rready = 1'b1;
      #1;
      while (!rvalid) begin @(negedge aclk); #1; end
      data.push_back(rdata);
      checks++;
      if (rid !== exp_id)            fail($sformatf("RID %0h expected %0h", rid, exp_id));
      if (rresp !== exp_resp)        fail($sformatf("RRESP %0b expected %0b", rresp, exp_resp));
      if (rlast !== (i == len))      fail($sformatf("RLAST=%0b on beat %0d of %0d", rlast, i, len));
      @(posedge aclk);
      #1 rready = 1'b0;
    end
  endtask

  // ---------------------------------------------------------------------------
  // Transaction-level helpers (update / check the reference memory)
  // ---------------------------------------------------------------------------
  task automatic write_burst(logic [ID_W-1:0] id, logic [31:0] addr, logic [7:0] len,
                             logic [2:0] size, logic [1:0] burst, logic [1:0] exp_resp,
                             bit random_strb = 0);
    logic [31:0] d[$];
    logic [3:0]  s[$];
    d.delete(); s.delete();   // portable: never rely on implicit re-initialisation
    for (int i = 0; i <= len; i++) begin
      logic [31:0] a = beat_addr(addr, burst, size, len, i);
      logic [3:0]  lanes;
      d.push_back({rnd(65535), rnd(65535)} ^ {addr[15:0], 8'(i), 8'(id)});
      // valid lanes of this beat
      lanes = 4'((1 << (1 << size)) - 1) << (a[1:0] & ~2'((1 << size) - 1));
      lanes = lanes & ~4'((1 << a[1:0]) - 1);
      s.push_back(random_strb ? (lanes & 4'(rnd(15))) : lanes);
      if (exp_resp == OKAY)
        for (int b = 0; b < 4; b++)
          if (s[i][b]) ref_mem[{a[31:2], 2'(b)}] = d[i][8*b +: 8];
    end
    fork
      send_aw(id, addr, len, size, burst);
      send_w(d, s);
    join
    recv_b(id, exp_resp);
  endtask

  task automatic read_burst(logic [ID_W-1:0] id, logic [31:0] addr, logic [7:0] len,
                            logic [2:0] size, logic [1:0] burst, logic [1:0] exp_resp);
    logic [31:0] d[$];
    fork
      send_ar(id, addr, len, size, burst);
      recv_r(id, len, exp_resp, d);
    join
    for (int i = 0; i <= len; i++) begin
      logic [31:0] a = beat_addr(addr, burst, size, len, i);
      logic [3:0]  lanes;
      lanes = 4'((1 << (1 << size)) - 1) << (a[1:0] & ~2'((1 << size) - 1));
      lanes = lanes & ~4'((1 << a[1:0]) - 1);
      for (int b = 0; b < 4; b++) begin
        logic [31:0] ba = {a[31:2], 2'(b)};
        if (exp_resp != OKAY) begin
          if (d[i] !== 32'd0) fail($sformatf("error beat %0d RDATA=%h expected 0", i, d[i]));
        end else if (lanes[b] && ref_mem.exists(ba) && d[i][8*b +: 8] !== ref_mem[ba]) begin
          fail($sformatf("RDATA mismatch addr=%h beat=%0d lane=%0d got=%h exp=%h",
                         ba, i, b, d[i][8*b +: 8], ref_mem[ba]));
        end
      end
    end
  endtask

  task automatic csr_write(logic [11:0] off, logic [31:0] val, logic [1:0] exp_resp = OKAY);
    logic [31:0] d[$];
    logic [3:0]  s[$];
    d.delete(); s.delete();
    d.push_back(val); s.push_back(4'hF);
    fork
      send_aw(4'h0, CSR_BASE | off, 8'd0, 3'd2, INCR);
      send_w(d, s);
    join
    recv_b(4'h0, exp_resp);
  endtask

  task automatic csr_check(logic [11:0] off, logic [31:0] exp_val);
    logic [31:0] d[$];
    fork
      send_ar(4'h0, CSR_BASE | off, 8'd0, 3'd2, INCR);
      recv_r(4'h0, 8'd0, OKAY, d);
    join
    checks++;
    if (d[0] !== exp_val) fail($sformatf("CSR[%h]=%h expected %h", off, d[0], exp_val));
  endtask

  // ---------------------------------------------------------------------------
  // Test sequence
  // ---------------------------------------------------------------------------
  initial begin : main
    logic [31:0] d[$];
    awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
    awid = 0; awaddr = 0; awlen = 0; awsize = 0; awburst = 0;
    arid = 0; araddr = 0; arlen = 0; arsize = 0; arburst = 0;
    wdata = 0; wstrb = 0; wlast = 0;
    if ($value$plusargs("seed=%d", seed)) $display("seed=%0d", seed);

    // Initialise memory so reads of unwritten bytes are deterministic (0)
    for (int i = 0; i < (1 << (MEM_ADDR_W - 2)); i++) dut.u_ram.mem[i] = 32'd0;
    for (int i = 0; i < (1 << MEM_ADDR_W); i++) ref_mem[i] = 8'd0;

    repeat (5) @(negedge aclk);
    aresetn = 1'b1;
    repeat (2) @(negedge aclk);

    $display("--- T1: CSR reset values and ID");
    csr_check(12'h000, 32'hA41D_0100);
    csr_check(12'h004, 32'h0);
    csr_check(12'h008, 32'h0);
    csr_check(12'h00C, 32'h0);
    csr_check(12'h010, 32'h0);
    csr_check(12'h014, 32'h0);

    $display("--- T2: single beat write / read");
    write_burst(4'h1, 32'h0000_0010, 8'd0, 3'd2, INCR, OKAY);
    read_burst (4'h1, 32'h0000_0010, 8'd0, 3'd2, INCR, OKAY);

    $display("--- T3: INCR 16 beats, then INCR 256 beats (max AXI4 length)");
    write_burst(4'h2, 32'h0000_0100, 8'd15, 3'd2, INCR, OKAY);
    read_burst (4'h2, 32'h0000_0100, 8'd15, 3'd2, INCR, OKAY);
    write_burst(4'h3, 32'h0000_0400, 8'd255, 3'd2, INCR, OKAY);
    read_burst (4'h3, 32'h0000_0400, 8'd255, 3'd2, INCR, OKAY);

    $display("--- T4: WRAP 4/8/16 starting mid-boundary");
    write_burst(4'h4, 32'h0000_0208, 8'd3,  3'd2, WRAP, OKAY);
    read_burst (4'h4, 32'h0000_0208, 8'd3,  3'd2, WRAP, OKAY);
    write_burst(4'h5, 32'h0000_0234, 8'd7,  3'd2, WRAP, OKAY);
    read_burst (4'h5, 32'h0000_0220, 8'd7,  3'd2, INCR, OKAY);
    write_burst(4'h6, 32'h0000_0302, 8'd15, 3'd1, WRAP, OKAY);
    read_burst (4'h6, 32'h0000_0300, 8'd7,  3'd2, INCR, OKAY);

    $display("--- T5: FIXED burst (FIFO-style) - last beat wins");
    write_burst(4'h7, 32'h0000_0500, 8'd3, 3'd2, FIXED, OKAY);
    read_burst (4'h7, 32'h0000_0500, 8'd3, 3'd2, FIXED, OKAY);

    $display("--- T6: narrow + unaligned INCR, random strobes");
    write_burst(4'h8, 32'h0000_0601, 8'd9, 3'd0, INCR, OKAY);
    write_burst(4'h9, 32'h0000_0613, 8'd5, 3'd1, INCR, OKAY);
    write_burst(4'hA, 32'h0000_0623, 8'd3, 3'd2, INCR, OKAY);
    write_burst(4'hB, 32'h0000_0640, 8'd7, 3'd2, INCR, OKAY, 1);
    read_burst (4'h8, 32'h0000_0600, 8'd31, 3'd2, INCR, OKAY);

    $display("--- T7: error responses");
    chk_master_legal = 1'b0;   // the next bursts are deliberately illegal
    write_burst(4'hC, 32'h0002_0000, 8'd3, 3'd2, INCR,  DECERR);  // decode miss
    read_burst (4'hC, 32'hFFFF_FFF0, 8'd1, 3'd2, INCR,  DECERR);
    write_burst(4'hD, 32'h0000_0700, 8'd2, 3'd2, WRAP,  SLVERR);  // WRAP len 3 beats
    read_burst (4'hD, 32'h0000_0702, 8'd3, 3'd2, WRAP,  SLVERR);  // WRAP unaligned
    read_burst (4'hD, 32'h0000_0700, 8'd0, 3'd3, INCR,  SLVERR);  // 8B size on 4B bus
    read_burst (4'hE, 32'h0000_0700, 8'd1, 3'd2, 2'b11, SLVERR);  // reserved burst
    read_burst (4'hE, CSR_BASE,      8'd1, 3'd2, INCR,  SLVERR);  // CSR burst
    read_burst (4'hE, CSR_BASE|12'h40, 8'd0, 3'd2, INCR, SLVERR); // unmapped CSR
    chk_master_legal = 1'b1;
    csr_check(12'h008, 32'h3);                                    // both sticky bits set
    csr_write(12'h008, 32'h1);                                    // W1C SLVERR_SEEN
    csr_check(12'h008, 32'h2);
    csr_write(12'h008, 32'h2);
    csr_check(12'h008, 32'h0);

    $display("--- T8: WR_PROTECT");
    csr_write(12'h004, 32'h1);
    write_burst(4'h1, 32'h0000_0010, 8'd0, 3'd2, INCR, SLVERR);   // ref_mem NOT updated
    read_burst (4'h1, 32'h0000_0010, 8'd0, 3'd2, INCR, OKAY);     // old data still there
    csr_write(12'h004, 32'h0);

    $display("--- T9: SCRATCH with byte strobes, counters, CNT_CLR");
    csr_write(12'h014, 32'hDEAD_BEEF);
    csr_check(12'h014, 32'hDEAD_BEEF);
    csr_check(12'h00C, 32'd11);   // OKAY memory write bursts so far (T2..T6)
    csr_check(12'h010, 32'd9);    // OKAY memory read  bursts so far (T2..T6, T8)
    csr_write(12'h004, 32'h2);    // CNT_CLR
    csr_check(12'h004, 32'h0);    // self-clearing, WR_PROTECT still 0
    csr_check(12'h00C, 32'd0);
    csr_check(12'h010, 32'd0);

    $display("--- T10: %0d outstanding writes (AW first, data later) + reads", OUTSTANDING);
    fork
      begin
        for (int i = 0; i < OUTSTANDING + 2; i++)
          send_aw(4'(i), 32'h0000_0800 + i * 16, 8'd3, 3'd2, INCR);
      end
      begin
        repeat (8) @(posedge aclk);  // W deliberately late
        for (int i = 0; i < OUTSTANDING + 2; i++) begin
          // The initial block is STATIC: variables declared in this loop body
          // are NOT re-created per iteration in every tool, so the queues
          // would keep growing (docs/08, lesson "static lifetime").
          // Clearing them explicitly is portable and intention-revealing.
          logic [31:0] wd[$];
          logic [3:0]  ws[$];
          wd.delete();
          ws.delete();
          for (int j = 0; j < 4; j++) begin
            wd.push_back(32'hC0DE_0000 | (i << 8) | j);
            ws.push_back(4'hF);
            for (int b = 0; b < 4; b++)
              ref_mem[32'h800 + i * 16 + j * 4 + b] = wd[j][8*b +: 8];
          end
          send_w(wd, ws);
        end
      end
      begin
        for (int i = 0; i < OUTSTANDING + 2; i++) recv_b(4'(i), OKAY);
      end
    join
    read_burst(4'h0, 32'h0000_0800, 8'd23, 3'd2, INCR, OKAY);

    $display("--- T11: concurrent read and write traffic to disjoint ranges");
    fork
      for (int i = 0; i < 8; i++) write_burst(4'(i), 32'h0000_0A00 + i * 32, 8'd7, 3'd2, INCR, OKAY);
      for (int i = 0; i < 8; i++) read_burst (4'(i), 32'h0000_0100,          8'd15, 3'd2, INCR, OKAY);
    join
    read_burst(4'h0, 32'h0000_0A00, 8'd63, 3'd2, INCR, OKAY);

    repeat (10) @(posedge aclk);
    if (errors == 0 && checks > 0)
      $display("\n*** SMOKE TEST PASSED *** (%0d checks)\n", checks);
    else
      $display("\n*** SMOKE TEST FAILED *** (%0d errors, %0d checks)\n", errors, checks);
    $finish;
  end

  // Waves on demand: +vcd   (Questa users normally use 'make smoke SIM=questa GUI=1')
  initial if ($test$plusargs("vcd")) begin
    $dumpfile("tb_smoke.vcd");
    $dumpvars(0, tb_smoke);
  end

  // Watchdog: a hang is a failure too
  initial begin
    #2ms;
    $display("\n*** SMOKE TEST FAILED *** (watchdog timeout - hang?)\n");
    $finish;
  end

endmodule : tb_smoke

`default_nettype wire
