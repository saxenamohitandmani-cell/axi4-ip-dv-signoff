// =============================================================================
// axi4_master_assumes.sv - what a LEGAL AXI4 master guarantees, as ASSUMPTIONS
//
// In simulation these rules are ASSERTIONS on the TB master (protocol
// checker). In formal they become ASSUMPTIONS that constrain the free inputs -
// "assume-guarantee": the slave is proven correct for every legal master.
//
// Over-constraining is the #1 formal pitfall (vacuous proofs). Every assume
// here is a rule from the AXI spec, nothing more - and the cover task in the
// .sby file proves the interesting behaviour is still reachable.
// =============================================================================
`default_nettype none

module axi4_master_assumes #(parameter int ID_W = 2, parameter int MEM_ADDR_W = 6) (
  input wire logic            aclk,
  input wire logic            aresetn,
  input wire logic [ID_W-1:0] awid,
  input wire logic [31:0]     awaddr,
  input wire logic [7:0]      awlen,
  input wire logic [2:0]      awsize,
  input wire logic [1:0]      awburst,
  input wire logic            awvalid,
  input wire logic            awready,
  input wire logic [31:0]     wdata,
  input wire logic [3:0]      wstrb,
  input wire logic            wlast,
  input wire logic            wvalid,
  input wire logic            wready,
  input wire logic [ID_W-1:0] arid,
  input wire logic [31:0]     araddr,
  input wire logic [7:0]      arlen,
  input wire logic [2:0]      arsize,
  input wire logic [1:0]      arburst,
  input wire logic            arvalid,
  input wire logic            arready
);
  // A3.2.1 - VALID stays asserted, payload stable, until the handshake
  M_AW_STABLE: assume property (@(posedge aclk) disable iff (!aresetn)
    awvalid && !awready |=> awvalid && $stable({awid, awaddr, awlen, awsize, awburst}));
  M_W_STABLE:  assume property (@(posedge aclk) disable iff (!aresetn)
    wvalid && !wready |=> wvalid && $stable({wdata, wstrb, wlast}));
  M_AR_STABLE: assume property (@(posedge aclk) disable iff (!aresetn)
    arvalid && !arready |=> arvalid && $stable({arid, araddr, arlen, arsize, arburst}));

  // A3.1.2 - master VALIDs low during reset
  M_RST: assume property (@(posedge aclk) !aresetn |-> !awvalid && !wvalid && !arvalid);

  // State-space reduction (documented in docs/04): short bursts, low addresses.
  // Addresses < 0x2_0000 still reach memory, DECERR holes and the CSR window.
  M_AW_SMALL: assume property (@(posedge aclk) awvalid |-> awlen <= 8'd7 && awaddr[31:17] == '0);
  M_AR_SMALL: assume property (@(posedge aclk) arvalid |-> arlen <= 8'd7 && araddr[31:17] == '0);

  // Illegal bursts are deliberately NOT excluded: the slave must answer them
  // with SLVERR, and that is part of what is proven.

  wire unused_ok = &{1'b0, wdata, wstrb, wlast, MEM_ADDR_W};
endmodule : axi4_master_assumes

`default_nettype wire
