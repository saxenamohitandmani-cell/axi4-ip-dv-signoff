// =============================================================================
// axi4_mem_fifo.sv
// Small synchronous first-word-fall-through FIFO used to buffer AW and AR
// requests (this is what gives the IP its "outstanding transactions" depth).
//
//  * DEPTH must be a power of two and >= 2
//  * push is ignored when full, pop is ignored when empty
//  * dout is valid whenever empty == 0
// =============================================================================
`default_nettype none

module axi4_mem_fifo #(
  parameter int WIDTH = 8,
  parameter int DEPTH = 4
) (
  input  wire logic             clk,
  input  wire logic             rst_n,
  input  wire logic             push,
  input  wire logic [WIDTH-1:0] din,
  input  wire logic             pop,
  output logic      [WIDTH-1:0] dout,
  output logic                  full,
  output logic                  empty,
  output logic [$clog2(DEPTH):0] count
);

  localparam int PW = $clog2(DEPTH);

  logic [WIDTH-1:0] storage [DEPTH];
  logic [PW:0]      wptr;
  logic [PW:0]      rptr;

  wire do_push = push && !full;
  wire do_pop  = pop  && !empty;

  assign empty = (wptr == rptr);
  assign full  = (wptr[PW] != rptr[PW]) && (wptr[PW-1:0] == rptr[PW-1:0]);
  assign count = wptr - rptr;
  assign dout  = storage[rptr[PW-1:0]];

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      wptr <= '0;
      rptr <= '0;
    end else begin
      if (do_push) wptr <= wptr + 1'b1;
      if (do_pop)  rptr <= rptr + 1'b1;
    end
  end

  // Storage has no reset: only entries between rptr and wptr are ever used.
  always_ff @(posedge clk) begin
    if (do_push) storage[wptr[PW-1:0]] <= din;
  end

endmodule : axi4_mem_fifo

`default_nettype wire
