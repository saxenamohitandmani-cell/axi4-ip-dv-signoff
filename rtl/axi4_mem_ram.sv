// =============================================================================
// axi4_mem_ram.sv
// 1 write port / 1 read port memory with byte enables.
//
//  * Write is synchronous (posedge clk).
//  * Read is asynchronous (combinational). The read controller registers the
//    data, so a read and a write to the same word in the same cycle returns
//    the OLD data. This matters for the scoreboard (see docs/05).
//  * No reset: contents are undefined (X in simulation) until written.
//    For an ASIC you would replace this file with an SRAM macro wrapper.
// =============================================================================
`default_nettype none

module axi4_mem_ram #(
  parameter int WORD_ADDR_W = 10          // 2**WORD_ADDR_W x 32-bit words
) (
  input  wire logic                   clk,
  // write port
  input  wire logic                   we,
  input  wire logic [WORD_ADDR_W-1:0] waddr,
  input  wire logic [31:0]            wdata,
  input  wire logic [3:0]             wbe,
  // read port
  input  wire logic [WORD_ADDR_W-1:0] raddr,
  output logic      [31:0]            rdata
);

  logic [31:0] mem [2**WORD_ADDR_W];

  // Plain 'always' (not always_ff) on purpose: SystemVerilog forbids any other
  // process from writing a variable that an always_ff writes, and testbenches
  // preload / backdoor-access RAM arrays (tb_top zero-fill, RAL peek/poke).
  // Questa enforces this as error vopt-7061. Synthesis result is identical.
  always @(posedge clk) begin
    if (we) begin
      if (wbe[0]) mem[waddr][ 7: 0] <= wdata[ 7: 0];
      if (wbe[1]) mem[waddr][15: 8] <= wdata[15: 8];
      if (wbe[2]) mem[waddr][23:16] <= wdata[23:16];
      if (wbe[3]) mem[waddr][31:24] <= wdata[31:24];
    end
  end

  assign rdata = mem[raddr];

endmodule : axi4_mem_ram

`default_nettype wire
