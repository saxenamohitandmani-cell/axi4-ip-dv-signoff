// =============================================================================
// axi4_mem_csr.sv
// Control / status registers. Single-beat 32-bit accesses only (the
// controllers return SLVERR for anything else, so this block never sees them).
//
//   0x000 ID       RO   32'hA41D_0100
//   0x004 CTRL     RW   [0] WR_PROTECT   [1] CNT_CLR (write 1 -> clear counters,
//                                        always reads 0)   [31:2] reserved, RO 0
//   0x008 STATUS   W1C  [0] SLVERR_SEEN  [1] DECERR_SEEN    [31:2] reserved
//   0x00C WR_CNT   RO   OKAY memory write bursts completed (wraps at 2**32)
//   0x010 RD_CNT   RO   OKAY memory read  bursts completed (wraps at 2**32)
//   0x014 SCRATCH  RW   32-bit scratch
//
// Priority rules (documented in docs/01_spec.md):
//   * CNT_CLR beats a counter increment in the same cycle.
//   * A hardware SET of a STATUS bit beats a software W1C in the same cycle.
// =============================================================================
`default_nettype none

module axi4_mem_csr
(
  input  wire logic        clk,
  input  wire logic        rst_n,
  // write port (from write controller)
  input  wire logic        we,
  input  wire logic [11:0] waddr,
  input  wire logic [31:0] wdata,
  input  wire logic [3:0]  wstrb,
  // read port (from read controller, combinational)
  input  wire logic [11:0] raddr,
  output logic      [31:0] rdata,
  // hardware events
  input  wire logic        ev_wr_ok,
  input  wire logic        ev_rd_ok,
  input  wire logic        ev_slverr,
  input  wire logic        ev_decerr,
  // control outputs
  output logic             wr_protect
);

  logic        ctrl_wr_protect_q;
  logic        st_slverr_q;
  logic        st_decerr_q;
  logic [31:0] wr_cnt_q;
  logic [31:0] rd_cnt_q;
  logic [31:0] scratch_q;

  // Byte-strobe merge helper
  function automatic logic [31:0] apply_strb(input logic [31:0] old_v,
                                             input logic [31:0] new_v,
                                             input logic [3:0]  strb);
    for (int i = 0; i < 4; i++)
      apply_strb[i*8 +: 8] = strb[i] ? new_v[i*8 +: 8] : old_v[i*8 +: 8];
  endfunction

  wire wr_ctrl    = we && (waddr == axi4_mem_pkg::CSR_CTRL);
  wire wr_status  = we && (waddr == axi4_mem_pkg::CSR_STATUS);
  wire wr_scratch = we && (waddr == axi4_mem_pkg::CSR_SCRATCH);

  // CTRL[1] CNT_CLR lives in byte lane 0
  wire cnt_clr    = wr_ctrl && wstrb[0] && wdata[1];

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      ctrl_wr_protect_q <= 1'b0;
      st_slverr_q       <= 1'b0;
      st_decerr_q       <= 1'b0;
      wr_cnt_q          <= '0;
      rd_cnt_q          <= '0;
      scratch_q         <= '0;
    end else begin
      // CTRL
      if (wr_ctrl && wstrb[0]) ctrl_wr_protect_q <= wdata[0];

      // STATUS: W1C, hardware set has priority
      if (ev_slverr)                          st_slverr_q <= 1'b1;
      else if (wr_status && wstrb[0] && wdata[0]) st_slverr_q <= 1'b0;
      if (ev_decerr)                          st_decerr_q <= 1'b1;
      else if (wr_status && wstrb[0] && wdata[1]) st_decerr_q <= 1'b0;

      // Counters: clear has priority over increment
      if (cnt_clr)       wr_cnt_q <= '0;
      else if (ev_wr_ok) wr_cnt_q <= wr_cnt_q + 32'd1;
      if (cnt_clr)       rd_cnt_q <= '0;
      else if (ev_rd_ok) rd_cnt_q <= rd_cnt_q + 32'd1;

      // SCRATCH
      if (wr_scratch) scratch_q <= apply_strb(scratch_q, wdata, wstrb);
    end
  end

  always_comb begin
    case (raddr)
      axi4_mem_pkg::CSR_ID:      rdata = axi4_mem_pkg::IP_ID_VALUE;
      axi4_mem_pkg::CSR_CTRL:    rdata = {30'd0, 1'b0, ctrl_wr_protect_q};
      axi4_mem_pkg::CSR_STATUS:  rdata = {30'd0, st_decerr_q, st_slverr_q};
      axi4_mem_pkg::CSR_WR_CNT:  rdata = wr_cnt_q;
      axi4_mem_pkg::CSR_RD_CNT:  rdata = rd_cnt_q;
      axi4_mem_pkg::CSR_SCRATCH: rdata = scratch_q;
      default:     rdata = 32'd0;
    endcase
  end

  assign wr_protect = ctrl_wr_protect_q;

endmodule : axi4_mem_csr

`default_nettype wire
