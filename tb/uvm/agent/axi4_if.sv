// =============================================================================
// axi4_if.sv - AXI4 interface with clocking blocks
//
// drv_cb : used by the MASTER driver. Inputs are sampled #1step before the
//          clock edge (i.e. the value the DUT also sees), outputs are driven
//          1 time unit after the edge. This removes TB/DUT races by
//          construction (compare with the hand-made negedge scheme in
//          tb/smoke/tb_smoke.sv).
// mon_cb : used by the passive monitor - samples everything.
// =============================================================================
`include "axi4_defines.svh"

interface axi4_if (input logic aclk, input logic aresetn);

  localparam int ID_W = `AXI4_ID_W;

  // AW
  logic [ID_W-1:0] awid;
  logic [31:0]     awaddr;
  logic [7:0]      awlen;
  logic [2:0]      awsize;
  logic [1:0]      awburst;
  logic            awlock;
  logic [3:0]      awcache;
  logic [2:0]      awprot;
  logic [3:0]      awqos;
  logic            awvalid;
  logic            awready;
  // W
  logic [31:0]     wdata;
  logic [3:0]      wstrb;
  logic            wlast;
  logic            wvalid;
  logic            wready;
  // B
  logic [ID_W-1:0] bid;
  logic [1:0]      bresp;
  logic            bvalid;
  logic            bready;
  // AR
  logic [ID_W-1:0] arid;
  logic [31:0]     araddr;
  logic [7:0]      arlen;
  logic [2:0]      arsize;
  logic [1:0]      arburst;
  logic            arlock;
  logic [3:0]      arcache;
  logic [2:0]      arprot;
  logic [3:0]      arqos;
  logic            arvalid;
  logic            arready;
  // R
  logic [ID_W-1:0] rid;
  logic [31:0]     rdata;
  logic [1:0]      rresp;
  logic            rlast;
  logic            rvalid;
  logic            rready;

  // Test control: 0 while a test deliberately sends illegal bursts
  logic            chk_master_legal = 1'b1;

  clocking drv_cb @(posedge aclk);
    default input #1step output #1;
    output awid, awaddr, awlen, awsize, awburst, awlock, awcache, awprot, awqos, awvalid;
    input  awready;
    output wdata, wstrb, wlast, wvalid;
    input  wready;
    input  bid, bresp, bvalid;
    output bready;
    output arid, araddr, arlen, arsize, arburst, arlock, arcache, arprot, arqos, arvalid;
    input  arready;
    input  rid, rdata, rresp, rlast, rvalid;
    output rready;
  endclocking

  clocking mon_cb @(posedge aclk);
    default input #1step;
    input aresetn;
    input awid, awaddr, awlen, awsize, awburst, awvalid, awready;
    input wdata, wstrb, wlast, wvalid, wready;
    input bid, bresp, bvalid, bready;
    input arid, araddr, arlen, arsize, arburst, arvalid, arready;
    input rid, rdata, rresp, rlast, rvalid, rready;
  endclocking

  // Drive all master outputs to idle (used during reset)
  task automatic master_idle();
    awvalid <= 1'b0; wvalid <= 1'b0; arvalid <= 1'b0;
    bready  <= 1'b0; rready <= 1'b0;
    awid <= '0; awaddr <= '0; awlen <= '0; awsize <= '0; awburst <= 2'b01;
    awlock <= 1'b0; awcache <= '0; awprot <= '0; awqos <= '0;
    wdata <= '0; wstrb <= '0; wlast <= 1'b0;
    arid <= '0; araddr <= '0; arlen <= '0; arsize <= '0; arburst <= 2'b01;
    arlock <= 1'b0; arcache <= '0; arprot <= '0; arqos <= '0;
  endtask

endinterface : axi4_if
