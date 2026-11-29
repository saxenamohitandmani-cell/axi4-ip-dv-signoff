// =============================================================================
// axi4_mem_rd_ctrl.sv
// Read-burst engine: pops one AR request at a time (in order) and returns
// ARLEN+1 beats on R with a registered output stage.
//
//   R_IDLE --(AR available)--> R_DATA --(last beat accepted)--> R_IDLE
//
// The R output registers are reloaded whenever they are empty or the current
// beat is being accepted (!rvalid || rready), giving 1 beat/cycle throughput
// inside a burst while never changing RDATA while RVALID && !RREADY.
//
// Error bursts return ARLEN+1 beats with RDATA = 0 and the error response.
// =============================================================================
`default_nettype none

module axi4_mem_rd_ctrl
#(
  parameter int          ID_W       = 4,
  parameter int          MEM_ADDR_W = 12,
  parameter logic [31:0] CSR_BASE   = 32'h0001_0000
) (
  input  wire logic                  clk,
  input  wire logic                  rst_n,
  // AR request from FIFO
  input  wire logic                  ar_avail,
  input  wire logic [ID_W-1:0]       ar_id,
  input  wire logic [31:0]           ar_addr,
  input  wire logic [7:0]            ar_len,
  input  wire logic [2:0]            ar_size,
  input  wire logic [1:0]            ar_burst,
  output logic                       ar_pop,
  // R channel
  output logic                       r_valid,
  output logic [ID_W-1:0]            r_id,
  output logic [31:0]                r_data,
  output logic [1:0]                 r_resp,
  output logic                       r_last,
  input  wire logic                  r_ready,
  // memory read port (combinational)
  output logic [MEM_ADDR_W-3:0]      mem_raddr,
  input  wire logic [31:0]           mem_rdata,
  // CSR read port (combinational)
  output logic [11:0]                csr_raddr,
  input  wire logic [31:0]           csr_rdata,
  // events (single-cycle pulses on last-beat handshake)
  output logic                       ev_rd_ok,
  output logic                       ev_slverr,
  output logic                       ev_decerr
);

  typedef enum logic [0:0] {R_IDLE = 1'b0, R_DATA = 1'b1} rstate_e;

  rstate_e          state_q;
  logic [ID_W-1:0]  id_q;
  logic [31:0]      addr_q;
  logic [7:0]       len_q;
  logic [2:0]       size_q;
  logic [1:0]       burst_q;
  logic [7:0]       beat_q;      // index of the next beat to load
  logic             done_q;      // all beats loaded into the output stage
  logic [3:0]       cause_q;
  logic             is_mem_q;
  logic             is_csr_q;

  // Output stage
  logic             rvalid_q;
  logic [31:0]      rdata_q;
  logic [1:0]       rresp_q;
  logic             rlast_q;

  wire        ar_in_mem = (ar_addr[31:MEM_ADDR_W] == '0);
  wire        ar_in_csr = (ar_addr[31:12] == CSR_BASE[31:12]);
  wire [3:0]  ar_cause  = axi4_mem_pkg::burst_error_cause(ar_in_mem, ar_in_csr, ar_addr, ar_len,
                                            ar_size, ar_burst, 1'b0, 1'b0);

  wire        burst_ok  = (cause_q == axi4_mem_pkg::CAUSE_NONE);
  wire [1:0]  resp      = axi4_mem_pkg::cause_to_resp(cause_q);
  wire        r_hs      = rvalid_q && r_ready;
  wire        stage_free = !rvalid_q || r_ready;

  assign ar_pop    = (state_q == R_IDLE) && ar_avail;

  assign r_valid   = rvalid_q;
  assign r_id      = id_q;
  assign r_data    = rdata_q;
  assign r_resp    = rresp_q;
  assign r_last    = rlast_q;

  assign mem_raddr = addr_q[MEM_ADDR_W-1:2];
  assign csr_raddr = addr_q[11:0];

  wire        last_hs   = r_hs && rlast_q;
  assign ev_rd_ok  = last_hs && (rresp_q == axi4_mem_pkg::RESP_OKAY) && is_mem_q;
  assign ev_slverr = last_hs && (rresp_q == axi4_mem_pkg::RESP_SLVERR);
  assign ev_decerr = last_hs && (rresp_q == axi4_mem_pkg::RESP_DECERR);

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      state_q  <= R_IDLE;
      id_q     <= '0;
      addr_q   <= '0;
      len_q    <= '0;
      size_q   <= '0;
      burst_q  <= '0;
      beat_q   <= '0;
      done_q   <= 1'b0;
      cause_q  <= axi4_mem_pkg::CAUSE_NONE;
      is_mem_q <= 1'b0;
      is_csr_q <= 1'b0;
      rvalid_q <= 1'b0;
      rdata_q  <= '0;
      rresp_q  <= axi4_mem_pkg::RESP_OKAY;
      rlast_q  <= 1'b0;
    end else begin
      case (state_q)
        R_IDLE: begin
          if (ar_avail) begin
            id_q     <= ar_id;
            addr_q   <= ar_addr;
            len_q    <= ar_len;
            size_q   <= ar_size;
            burst_q  <= ar_burst;
            beat_q   <= '0;
            done_q   <= 1'b0;
            cause_q  <= ar_cause;
            is_mem_q <= ar_in_mem;
            is_csr_q <= ar_in_csr;
            state_q  <= R_DATA;
          end
        end
        R_DATA: begin
          if (stage_free) begin
            if (!done_q) begin
              // load the next beat into the output stage
              rvalid_q <= 1'b1;
              rresp_q  <= resp;
              rlast_q  <= (beat_q == len_q);
              if (!burst_ok)     rdata_q <= 32'd0;
              else if (is_csr_q) rdata_q <= csr_rdata;
              else               rdata_q <= mem_rdata;
              addr_q   <= axi4_mem_pkg::next_beat_addr(addr_q, burst_q, size_q, len_q);
              beat_q   <= beat_q + 8'd1;
              if (beat_q == len_q) done_q <= 1'b1;
            end else begin
              // last beat accepted (or stage empty) and nothing left to send
              rvalid_q <= 1'b0;
              rlast_q  <= 1'b0;
              state_q  <= R_IDLE;
            end
          end
        end
        default: state_q <= R_IDLE;
      endcase
    end
  end

endmodule : axi4_mem_rd_ctrl

`default_nettype wire
