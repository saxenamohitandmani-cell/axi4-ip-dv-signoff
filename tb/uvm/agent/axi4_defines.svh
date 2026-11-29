// =============================================================================
// axi4_defines.svh - TB-wide compile-time constants
// =============================================================================
`ifndef AXI4_DEFINES_SVH
`define AXI4_DEFINES_SVH

// ID width used by the TB (must match the DUT ID_W parameter in tb_top)
`ifndef AXI4_ID_W
  `define AXI4_ID_W 4
`endif

`endif
