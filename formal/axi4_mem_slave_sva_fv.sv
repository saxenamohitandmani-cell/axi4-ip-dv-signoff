// =============================================================================
// axi4_mem_slave_sva_fv.sv - formal top for CONCURRENT SVA (Tabby CAD/Verific,
// Jasper, Questa Formal). Proves the SAME assertion files used in simulation:
//   * sva/axi4_protocol_checker.sv   (black-box, instantiated here)
//   * sva/axi4_mem_slave_sva.sv      (white-box, attached by the bind file)
// under the master assumptions in axi4_master_assumes.sv.
//
// Liveness (MAX_WAIT) is disabled: with an unconstrained master that never
// raises BREADY, "the slave answers within N cycles" is simply false. Proving
// liveness needs fairness assumptions on BREADY/RREADY - an exercise in docs/04.
// =============================================================================
`default_nettype none

module axi4_mem_slave_sva_fv #(
  parameter int ID_W        = 2,
  parameter int MEM_ADDR_W  = 6,
  parameter int OUTSTANDING = 2
) (
  input wire logic            aclk,
  input wire logic            aresetn,
  input wire logic [ID_W-1:0] awid,
  input wire logic [31:0]     awaddr,
  input wire logic [7:0]      awlen,
  input wire logic [2:0]      awsize,
  input wire logic [1:0]      awburst,
  input wire logic            awvalid,
  input wire logic [31:0]     wdata,
  input wire logic [3:0]      wstrb,
  input wire logic            wlast,
  input wire logic            wvalid,
  input wire logic            bready,
  input wire logic [ID_W-1:0] arid,
  input wire logic [31:0]     araddr,
  input wire logic [7:0]      arlen,
  input wire logic [2:0]      arsize,
  input wire logic [1:0]      arburst,
  input wire logic            arvalid,
  input wire logic            rready
);
  wire            awready, wready, bvalid, arready, rvalid, rlast;
  wire [ID_W-1:0] bid, rid;
  wire [1:0]      bresp, rresp;
  wire [31:0]     rdata;

  // reset low in the first cycle only
  reg init = 1'b1;
  always @(posedge aclk) init <= 1'b0;
  M_INIT_RST: assume property (@(posedge aclk) init |-> !aresetn);
  M_RUN:      assume property (@(posedge aclk) !init |-> aresetn);

  axi4_mem_slave #(.ID_W(ID_W), .MEM_ADDR_W(MEM_ADDR_W), .OUTSTANDING(OUTSTANDING)) dut (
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

  axi4_master_assumes #(.ID_W(ID_W), .MEM_ADDR_W(MEM_ADDR_W)) u_assume (
    .aclk(aclk), .aresetn(aresetn),
    .awid(awid), .awaddr(awaddr), .awlen(awlen), .awsize(awsize), .awburst(awburst),
    .awvalid(awvalid), .awready(awready),
    .wdata(wdata), .wstrb(wstrb), .wlast(wlast), .wvalid(wvalid), .wready(wready),
    .arid(arid), .araddr(araddr), .arlen(arlen), .arsize(arsize), .arburst(arburst),
    .arvalid(arvalid), .arready(arready)
  );

  // master legality is NOT assumed (illegal bursts are legal stimulus here),
  // so the checker's master-legality group is switched off
  axi4_protocol_checker #(.ID_W(ID_W), .MAX_WAIT(0), .TBL_DEPTH(8)) u_chk (
    .aclk(aclk), .aresetn(aresetn), .chk_master_legal(1'b0),
    .awid(awid), .awaddr(awaddr), .awlen(awlen), .awsize(awsize), .awburst(awburst),
    .awvalid(awvalid), .awready(awready),
    .wdata(wdata), .wstrb(wstrb), .wlast(wlast), .wvalid(wvalid), .wready(wready),
    .bid(bid), .bresp(bresp), .bvalid(bvalid), .bready(bready),
    .arid(arid), .araddr(araddr), .arlen(arlen), .arsize(arsize), .arburst(arburst),
    .arvalid(arvalid), .arready(arready),
    .rid(rid), .rdata(rdata), .rresp(rresp), .rlast(rlast), .rvalid(rvalid), .rready(rready)
  );

  // WLAST is ignored by the DUT, but the checker's AXI_W_LAST rule is a MASTER
  // rule - assume it so the checker's beat model stays aligned with AWLEN.
  M_WLAST: assume property (@(posedge aclk) disable iff (!aresetn)
    wvalid && wready && u_chk.w_addr_known |-> wlast == (u_chk.wbeat == u_chk.aw_len_tbl[u_chk.w_ptr]));

endmodule : axi4_mem_slave_sva_fv

`default_nettype wire
