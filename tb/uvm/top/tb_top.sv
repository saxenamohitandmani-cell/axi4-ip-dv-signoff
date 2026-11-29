// =============================================================================
// tb_top.sv - UVM testbench top
// =============================================================================
`timescale 1ns/1ps
`include "uvm_macros.svh"
`include "axi4_defines.svh"

module tb_top;
  import uvm_pkg::*;
  import axi4_test_pkg::*;

  localparam int          ID_W        = `AXI4_ID_W;
  localparam int          MEM_ADDR_W  = 12;
  localparam int          OUTSTANDING = 4;
  localparam logic [31:0] CSR_BASE    = 32'h0001_0000;

  // ---------------------------------------------------------------------------
  // Clock and reset (100 MHz)
  // ---------------------------------------------------------------------------
  logic aclk    = 1'b0;
  logic aresetn = 1'b0;
  always #5 aclk = ~aclk;

  initial begin
    int unsigned rst_cycles;
    rst_cycles = 10;
    void'($value$plusargs("RST_CYCLES=%d", rst_cycles));
    repeat (rst_cycles) @(posedge aclk);
    aresetn <= 1'b1;
  end

  // ---------------------------------------------------------------------------
  // Interface + DUT
  // ---------------------------------------------------------------------------
  axi4_if axi (.aclk(aclk), .aresetn(aresetn));

  axi4_mem_slave #(
    .ID_W(ID_W), .MEM_ADDR_W(MEM_ADDR_W), .OUTSTANDING(OUTSTANDING), .CSR_BASE(CSR_BASE)
  ) dut (
    .aclk          (aclk),
    .aresetn       (aresetn),
    .s_axi_awid    (axi.awid),    .s_axi_awaddr (axi.awaddr), .s_axi_awlen  (axi.awlen),
    .s_axi_awsize  (axi.awsize),  .s_axi_awburst(axi.awburst),.s_axi_awlock (axi.awlock),
    .s_axi_awcache (axi.awcache), .s_axi_awprot (axi.awprot), .s_axi_awqos  (axi.awqos),
    .s_axi_awvalid (axi.awvalid), .s_axi_awready(axi.awready),
    .s_axi_wdata   (axi.wdata),   .s_axi_wstrb  (axi.wstrb),  .s_axi_wlast  (axi.wlast),
    .s_axi_wvalid  (axi.wvalid),  .s_axi_wready (axi.wready),
    .s_axi_bid     (axi.bid),     .s_axi_bresp  (axi.bresp),  .s_axi_bvalid (axi.bvalid),
    .s_axi_bready  (axi.bready),
    .s_axi_arid    (axi.arid),    .s_axi_araddr (axi.araddr), .s_axi_arlen  (axi.arlen),
    .s_axi_arsize  (axi.arsize),  .s_axi_arburst(axi.arburst),.s_axi_arlock (axi.arlock),
    .s_axi_arcache (axi.arcache), .s_axi_arprot (axi.arprot), .s_axi_arqos  (axi.arqos),
    .s_axi_arvalid (axi.arvalid), .s_axi_arready(axi.arready),
    .s_axi_rid     (axi.rid),     .s_axi_rdata  (axi.rdata),  .s_axi_rresp  (axi.rresp),
    .s_axi_rlast   (axi.rlast),   .s_axi_rvalid (axi.rvalid), .s_axi_rready (axi.rready)
  );

  // Black-box protocol checker on the interface (white-box SVA comes via bind)
  axi4_protocol_checker #(.ID_W(ID_W), .MAX_WAIT(1000)) u_proto_chk (
    .aclk(aclk), .aresetn(aresetn), .chk_master_legal(axi.chk_master_legal),
    .awid(axi.awid), .awaddr(axi.awaddr), .awlen(axi.awlen), .awsize(axi.awsize),
    .awburst(axi.awburst), .awvalid(axi.awvalid), .awready(axi.awready),
    .wdata(axi.wdata), .wstrb(axi.wstrb), .wlast(axi.wlast), .wvalid(axi.wvalid), .wready(axi.wready),
    .bid(axi.bid), .bresp(axi.bresp), .bvalid(axi.bvalid), .bready(axi.bready),
    .arid(axi.arid), .araddr(axi.araddr), .arlen(axi.arlen), .arsize(axi.arsize),
    .arburst(axi.arburst), .arvalid(axi.arvalid), .arready(axi.arready),
    .rid(axi.rid), .rdata(axi.rdata), .rresp(axi.rresp), .rlast(axi.rlast),
    .rvalid(axi.rvalid), .rready(axi.rready)
  );

  // ---------------------------------------------------------------------------
  // Memory initialisation: zero-fill so the scoreboard knows every byte.
  // +NO_MEM_INIT leaves it X (useful for X-propagation experiments, docs/08).
  // ---------------------------------------------------------------------------
  initial begin
    if (!$test$plusargs("NO_MEM_INIT"))
      for (int i = 0; i < (1 << (MEM_ADDR_W - 2)); i++) dut.u_ram.mem[i] = 32'd0;
  end

  // ---------------------------------------------------------------------------
  // UVM
  // ---------------------------------------------------------------------------
  initial begin
    $timeformat(-9, 0, " ns", 10);
    uvm_config_db#(virtual axi4_if)::set(null, "uvm_test_top", "vif", axi);
    uvm_config_db#(int unsigned)::set(null, "uvm_test_top", "mem_bytes", 1 << MEM_ADDR_W);
    uvm_config_db#(int unsigned)::set(null, "uvm_test_top", "outstanding", OUTSTANDING);
    run_test();
  end

  // Waves for non-GUI runs: +WAVES  (Questa: wlf via 'log -r /*' in wave.do)
  initial if ($test$plusargs("VCD")) begin
    $dumpfile("waves.vcd");
    $dumpvars(0, tb_top);
  end

endmodule : tb_top
