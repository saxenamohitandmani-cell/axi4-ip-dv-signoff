// =============================================================================
// axi4_types.svh - enums and the TB's INDEPENDENT AXI address arithmetic
//
// These functions are written differently from rtl/axi4_mem_pkg.sv on
// purpose (modulo arithmetic and a byte-by-byte lane scan instead of masks
// and shifts). If both were copies of each other, a spec misunderstanding
// would be in both and the scoreboard could never catch it.
// =============================================================================

localparam int AXI4_ID_W = `AXI4_ID_W;

typedef enum bit [1:0] {
  AXI4_FIXED      = 2'b00,
  AXI4_INCR       = 2'b01,
  AXI4_WRAP       = 2'b10,
  AXI4_BURST_RSVD = 2'b11
} axi4_burst_e;

typedef enum bit [1:0] {
  AXI4_OKAY   = 2'b00,
  AXI4_EXOKAY = 2'b01,
  AXI4_SLVERR = 2'b10,
  AXI4_DECERR = 2'b11
} axi4_resp_e;

typedef enum bit {
  AXI4_READ  = 1'b0,
  AXI4_WRITE = 1'b1
} axi4_dir_e;

// Address of beat n (0-based) of a burst - AMBA AXI spec A3.4.1
function automatic bit [31:0] axi4_beat_addr(bit [31:0] start, axi4_burst_e burst,
                                             bit [2:0] size, bit [7:0] len, int unsigned n);
  longint unsigned nb    = longint'(1) << size;
  longint unsigned total = nb * (longint'(len) + 1);
  longint unsigned lower;
  if (n == 0 || burst == AXI4_FIXED) return start;
  if (burst == AXI4_WRAP) begin
    lower = (longint'(start) / total) * total;                     // wrap boundary
    return 32'(lower + ((longint'(start) - lower + n * nb) % total));
  end
  return 32'((longint'(start) / nb) * nb + n * nb);                // INCR (and reserved)
endfunction

// Byte lanes (of a 32-bit bus) that carry valid data for a beat
function automatic bit [3:0] axi4_lane_mask(bit [31:0] beat_addr, bit [2:0] size);
  longint unsigned nb      = (size > 2) ? 4 : (longint'(1) << size);
  longint unsigned aligned = (longint'(beat_addr) / nb) * nb;
  bit [3:0] m = '0;
  for (int b = 0; b < 4; b++) begin
    longint unsigned byte_addr = (longint'(beat_addr) / 4) * 4 + b;
    if (byte_addr >= beat_addr && byte_addr < aligned + nb) m[b] = 1'b1;
  end
  return m;
endfunction
