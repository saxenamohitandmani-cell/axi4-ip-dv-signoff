// =============================================================================
// axi4_mem_pkg.sv
// Shared constants and pure functions for the AXI4 memory slave IP.
//
// Everything in here is *design* knowledge. The UVM reference model in
// tb/uvm/env deliberately re-implements the same rules independently, so a
// bug in this package cannot hide itself by also being in the checker.
// =============================================================================
`default_nettype none

package axi4_mem_pkg;

  // ---------------------------------------------------------------------------
  // Bus geometry (fixed for this IP: 32-bit data, 32-bit address)
  // ---------------------------------------------------------------------------
  localparam int AXI_ADDR_W = 32;
  localparam int AXI_DATA_W = 32;
  localparam int AXI_STRB_W = AXI_DATA_W / 8;
  localparam int MAX_SIZE   = 2;            // log2(AXI_STRB_W): 4 bytes per beat

  // ---------------------------------------------------------------------------
  // AXI encodings
  // ---------------------------------------------------------------------------
  localparam logic [1:0] BURST_FIXED = 2'b00;
  localparam logic [1:0] BURST_INCR  = 2'b01;
  localparam logic [1:0] BURST_WRAP  = 2'b10;

  localparam logic [1:0] RESP_OKAY   = 2'b00;
  localparam logic [1:0] RESP_EXOKAY = 2'b01;
  localparam logic [1:0] RESP_SLVERR = 2'b10;
  localparam logic [1:0] RESP_DECERR = 2'b11;

  // ---------------------------------------------------------------------------
  // CSR map (offsets inside the 4 KB CSR window)
  // ---------------------------------------------------------------------------
  localparam logic [11:0] CSR_ID      = 12'h000;  // RO   IP identification
  localparam logic [11:0] CSR_CTRL    = 12'h004;  // RW   [0] WR_PROTECT, [1] CNT_CLR (self-clearing)
  localparam logic [11:0] CSR_STATUS  = 12'h008;  // W1C  [0] SLVERR_SEEN, [1] DECERR_SEEN
  localparam logic [11:0] CSR_WR_CNT  = 12'h00C;  // RO   completed OKAY memory write bursts
  localparam logic [11:0] CSR_RD_CNT  = 12'h010;  // RO   completed OKAY memory read bursts
  localparam logic [11:0] CSR_SCRATCH = 12'h014;  // RW   scratch register

  localparam logic [31:0] IP_ID_VALUE = 32'hA41D_0100; // "AXI Dv" v1.00

  // ---------------------------------------------------------------------------
  // Error causes (internal - used for debug visibility, SVA and coverage)
  // ---------------------------------------------------------------------------
  localparam logic [3:0] CAUSE_NONE         = 4'd0;
  localparam logic [3:0] CAUSE_DECODE       = 4'd1; // address hits no region      -> DECERR
  localparam logic [3:0] CAUSE_BURST_TYPE   = 4'd2; // AxBURST == 2'b11 (reserved) -> SLVERR
  localparam logic [3:0] CAUSE_WRAP_LEN     = 4'd3; // WRAP with len not 2/4/8/16  -> SLVERR
  localparam logic [3:0] CAUSE_SIZE         = 4'd4; // AxSIZE wider than the bus   -> SLVERR
  localparam logic [3:0] CAUSE_WRAP_ALIGN   = 4'd5; // WRAP start not size-aligned -> SLVERR
  localparam logic [3:0] CAUSE_CSR_SHAPE    = 4'd6; // CSR access not 1 beat x 4B  -> SLVERR
  localparam logic [3:0] CAUSE_CSR_UNMAPPED = 4'd7; // CSR offset not implemented  -> SLVERR
  localparam logic [3:0] CAUSE_WR_PROTECT   = 4'd8; // memory write while protected -> SLVERR

  // ---------------------------------------------------------------------------
  // Address of the next beat of a burst (AMBA AXI spec, section A3.4.1)
  //   FIXED : same address every beat
  //   INCR  : aligned(addr) + bytes   (first beat may be unaligned)
  //   WRAP  : increments, wrapping at a (bytes * beats) aligned boundary
  // ---------------------------------------------------------------------------
  function automatic logic [31:0] next_beat_addr(input logic [31:0] addr,
                                                 input logic [1:0]  burst,
                                                 input logic [2:0]  size,
                                                 input logic [7:0]  len);
    logic [31:0] nbytes;
    logic [31:0] aligned;
    logic [31:0] incr;
    logic [31:0] wrap_mask;
    nbytes    = 32'd1 << size;
    aligned   = addr & ~(nbytes - 32'd1);
    incr      = aligned + nbytes;
    // (len+1) << size == bytes in the burst; a shift is much cheaper than a
    // multiplier (in silicon AND for formal tools)
    wrap_mask = (({24'd0, len} + 32'd1) << size) - 32'd1;
    case (burst)
      BURST_FIXED: next_beat_addr = addr;
      BURST_WRAP : next_beat_addr = (addr & ~wrap_mask) | (incr & wrap_mask);
      default    : next_beat_addr = incr;
    endcase
  endfunction

  // ---------------------------------------------------------------------------
  // Byte lanes that carry valid data for a beat at 'addr' of width 2**size.
  // For an unaligned first beat, lanes below addr[1:0] are not valid.
  // ---------------------------------------------------------------------------
  function automatic logic [3:0] beat_lane_mask(input logic [31:0] addr,
                                                input logic [2:0]  size);
    logic [3:0] nbytes;
    logic [1:0] base;
    logic [3:0] mask;
    nbytes = 4'd1 << size[1:0];
    base   = addr[1:0] & ~(nbytes[1:0] - 2'd1);
    case (size[1:0])
      2'd0:    mask = 4'b0001;
      2'd1:    mask = 4'b0011;
      default: mask = 4'b1111;
    endcase
    mask = mask << base;
    mask = mask & ~((4'b0001 << addr[1:0]) - 4'b0001);
    beat_lane_mask = mask;
  endfunction

  // ---------------------------------------------------------------------------
  // Is a CSR offset implemented?
  // ---------------------------------------------------------------------------
  function automatic logic csr_offset_valid(input logic [11:0] offset);
    case (offset)
      CSR_ID, CSR_CTRL, CSR_STATUS, CSR_WR_CNT, CSR_RD_CNT, CSR_SCRATCH:
               csr_offset_valid = 1'b1;
      default: csr_offset_valid = 1'b0;
    endcase
  endfunction

  // ---------------------------------------------------------------------------
  // Classify a burst at the moment it starts. Precedence (first match wins):
  //   1. decode miss                     -> DECERR
  //   2. illegal burst encoding / size   -> SLVERR
  //   3. CSR rules                       -> SLVERR
  //   4. memory write while WR_PROTECT   -> SLVERR
  // ---------------------------------------------------------------------------
  function automatic logic [3:0] burst_error_cause(input logic        in_mem,
                                                   input logic        in_csr,
                                                   input logic [31:0] addr,
                                                   input logic [7:0]  len,
                                                   input logic [2:0]  size,
                                                   input logic [1:0]  burst,
                                                   input logic        is_write,
                                                   input logic        wr_protect);
    logic [31:0] nbytes;
    nbytes = 32'd1 << size;
    if (!in_mem && !in_csr)
      burst_error_cause = CAUSE_DECODE;
    else if (burst == 2'b11)
      burst_error_cause = CAUSE_BURST_TYPE;
    else if (size > 3'(MAX_SIZE))
      burst_error_cause = CAUSE_SIZE;
    else if (burst == BURST_WRAP && !(len == 8'd1 || len == 8'd3 || len == 8'd7 || len == 8'd15))
      burst_error_cause = CAUSE_WRAP_LEN;
    else if (burst == BURST_WRAP && ((addr & (nbytes - 32'd1)) != 32'd0))
      burst_error_cause = CAUSE_WRAP_ALIGN;
    else if (in_csr && (len != 8'd0 || size != 3'd2 || addr[1:0] != 2'b00))
      burst_error_cause = CAUSE_CSR_SHAPE;
    else if (in_csr && !csr_offset_valid(addr[11:0]))
      burst_error_cause = CAUSE_CSR_UNMAPPED;
    else if (in_mem && is_write && wr_protect)
      burst_error_cause = CAUSE_WR_PROTECT;
    else
      burst_error_cause = CAUSE_NONE;
  endfunction

  function automatic logic [1:0] cause_to_resp(input logic [3:0] cause);
    case (cause)
      CAUSE_NONE:   cause_to_resp = RESP_OKAY;
      CAUSE_DECODE: cause_to_resp = RESP_DECERR;
      default:      cause_to_resp = RESP_SLVERR;
    endcase
  endfunction

endpackage : axi4_mem_pkg

`default_nettype wire
