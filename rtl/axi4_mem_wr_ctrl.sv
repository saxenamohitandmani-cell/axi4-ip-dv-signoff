// =============================================================================
// axi4_mem_wr_ctrl.sv
// Write-burst engine: pops one AW request at a time (in order), accepts every
// W beat of that burst, writes memory/CSR when the burst is legal, then
// returns exactly one B response.
//
//   W_IDLE --(AW available)--> W_DATA --(last beat accepted)--> W_RESP
//     ^                                                           |
//     +------------------------(BREADY)---------------------------+
//
// Notes
//  * The beat count comes from AWLEN, not WLAST. WLAST errors are a master
//    protocol violation and are flagged by the SVA protocol checker.
//  * Error bursts still accept all W beats (AXI requires this) but discard
//    the data.
//  * Write strobes are ANDed with the valid byte lanes of the beat
//    (defensive design against masters asserting strobes on invalid lanes).
// =============================================================================
`default_nettype none

module axi4_mem_wr_ctrl
#(
  parameter int          ID_W       = 4,
  parameter int          MEM_ADDR_W = 12,
  parameter logic [31:0] CSR_BASE   = 32'h0001_0000
) (
  input  wire logic                  clk,
  input  wire logic                  rst_n,
  // AW request from FIFO
  input  wire logic                  aw_avail,
  input  wire logic [ID_W-1:0]       aw_id,
  input  wire logic [31:0]           aw_addr,
  input  wire logic [7:0]            aw_len,
  input  wire logic [2:0]            aw_size,
  input  wire logic [1:0]            aw_burst,
  output logic                       aw_pop,
  // W channel
  input  wire logic                  w_valid,
  input  wire logic [31:0]           w_data,
  input  wire logic [3:0]            w_strb,
  output logic                       w_ready,
  // B channel
  output logic                       b_valid,
  output logic [ID_W-1:0]            b_id,
  output logic [1:0]                 b_resp,
  input  wire logic                  b_ready,
  // memory write port
  output logic                       mem_we,
  output logic [MEM_ADDR_W-3:0]      mem_waddr,
  output logic [31:0]                mem_wdata,
  output logic [3:0]                 mem_wbe,
  // CSR write port
  output logic                       csr_we,
  output logic [11:0]                csr_waddr,
  output logic [31:0]                csr_wdata,
  output logic [3:0]                 csr_wstrb,
  input  wire logic                  wr_protect,
  // events (single-cycle pulses on B handshake)
  output logic                       ev_wr_ok,
  output logic                       ev_slverr,
  output logic                       ev_decerr
);

  typedef enum logic [1:0] {W_IDLE = 2'd0, W_DATA = 2'd1, W_RESP = 2'd2} wstate_e;

  wstate_e          state_q;
  logic [ID_W-1:0]  id_q;
  logic [31:0]      addr_q;
  logic [7:0]       len_q;
  logic [2:0]       size_q;
  logic [1:0]       burst_q;
  logic [7:0]       beat_q;
  logic [3:0]       cause_q;
  logic             is_mem_q;
  logic             is_csr_q;

  // Region decode of the request at the FIFO head
  wire        aw_in_mem = (aw_addr[31:MEM_ADDR_W] == '0);
  wire        aw_in_csr = (aw_addr[31:12] == CSR_BASE[31:12]);
  wire [3:0]  aw_cause  = axi4_mem_pkg::burst_error_cause(aw_in_mem, aw_in_csr, aw_addr, aw_len,
                                            aw_size, aw_burst, 1'b1, wr_protect);

  wire        w_hs     = w_valid && w_ready;
  wire        b_hs     = b_valid && b_ready;
  wire        burst_ok = (cause_q == axi4_mem_pkg::CAUSE_NONE);
  wire [1:0]  resp     = axi4_mem_pkg::cause_to_resp(cause_q);

  assign aw_pop  = (state_q == W_IDLE) && aw_avail;
  assign w_ready = (state_q == W_DATA);
  assign b_valid = (state_q == W_RESP);
  assign b_id    = id_q;
  assign b_resp  = resp;

  // Memory / CSR write ports
  assign mem_we    = w_hs && burst_ok && is_mem_q;
  assign mem_waddr = addr_q[MEM_ADDR_W-1:2];
  assign mem_wdata = w_data;
  assign mem_wbe   = w_strb & axi4_mem_pkg::beat_lane_mask(addr_q, size_q);

  assign csr_we    = w_hs && burst_ok && is_csr_q;
  assign csr_waddr = addr_q[11:0];
  assign csr_wdata = w_data;
  assign csr_wstrb = w_strb;

  // Events
  assign ev_wr_ok  = b_hs && burst_ok && is_mem_q;
  assign ev_slverr = b_hs && (resp == axi4_mem_pkg::RESP_SLVERR);
  assign ev_decerr = b_hs && (resp == axi4_mem_pkg::RESP_DECERR);

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      state_q  <= W_IDLE;
      id_q     <= '0;
      addr_q   <= '0;
      len_q    <= '0;
      size_q   <= '0;
      burst_q  <= '0;
      beat_q   <= '0;
      cause_q  <= axi4_mem_pkg::CAUSE_NONE;
      is_mem_q <= 1'b0;
      is_csr_q <= 1'b0;
    end else begin
      case (state_q)
        W_IDLE: begin
          if (aw_avail) begin
            id_q     <= aw_id;
            addr_q   <= aw_addr;
            len_q    <= aw_len;
            size_q   <= aw_size;
            burst_q  <= aw_burst;
            beat_q   <= '0;
            cause_q  <= aw_cause;
            is_mem_q <= aw_in_mem;
            is_csr_q <= aw_in_csr;
            state_q  <= W_DATA;
          end
        end
        W_DATA: begin
          if (w_hs) begin
            addr_q <= axi4_mem_pkg::next_beat_addr(addr_q, burst_q, size_q, len_q);
            beat_q <= beat_q + 8'd1;
            if (beat_q == len_q) state_q <= W_RESP;
          end
        end
        W_RESP: begin
          if (b_hs) state_q <= W_IDLE;
        end
        default: state_q <= W_IDLE;
      endcase
    end
  end

endmodule : axi4_mem_wr_ctrl

`default_nettype wire
