// =============================================================================
// axi4_ref_model.svh - SPEC-level expected-behaviour functions
//
// Written from docs/01_spec.md, NOT from the RTL. Used by the scoreboard
// (checking) and by the coverage model (which error cause happened).
// =============================================================================

typedef enum int {
  CAUSE_NONE,
  CAUSE_DECODE,        // -> DECERR
  CAUSE_BURST_TYPE,    // -> SLVERR (reserved AxBURST)
  CAUSE_SIZE,          // -> SLVERR (AxSIZE > 4 bytes)
  CAUSE_WRAP_LEN,      // -> SLVERR
  CAUSE_WRAP_ALIGN,    // -> SLVERR
  CAUSE_CSR_SHAPE,     // -> SLVERR (CSR access not 1 x 32-bit aligned)
  CAUSE_CSR_UNMAPPED,  // -> SLVERR
  CAUSE_WR_PROTECT     // -> SLVERR (memory write while CTRL.WR_PROTECT=1)
} axi4_cause_e;

// CSR offsets (spec section 5)
localparam bit [11:0] CSR_OFF_ID      = 12'h000;
localparam bit [11:0] CSR_OFF_CTRL    = 12'h004;
localparam bit [11:0] CSR_OFF_STATUS  = 12'h008;
localparam bit [11:0] CSR_OFF_WR_CNT  = 12'h00C;
localparam bit [11:0] CSR_OFF_RD_CNT  = 12'h010;
localparam bit [11:0] CSR_OFF_SCRATCH = 12'h014;
localparam bit [31:0] CSR_ID_VALUE    = 32'hA41D_0100;

function automatic bit axi4_in_mem(axi4_env_cfg cfg, bit [31:0] addr);
  return addr < cfg.mem_bytes;
endfunction

function automatic bit axi4_in_csr(axi4_env_cfg cfg, bit [31:0] addr);
  return addr >= cfg.csr_base && addr < cfg.csr_base + 32'h1000;
endfunction

function automatic axi4_cause_e axi4_expected_cause(axi4_env_cfg cfg, axi4_seq_item t, bit wr_protect);
  bit in_mem = axi4_in_mem(cfg, t.addr);
  bit in_csr = axi4_in_csr(cfg, t.addr);
  int unsigned nbytes = 1 << t.size;
  if (!in_mem && !in_csr)                                  return CAUSE_DECODE;
  if (t.burst == AXI4_BURST_RSVD)                          return CAUSE_BURST_TYPE;
  if (t.size > 2)                                          return CAUSE_SIZE;
  if (t.burst == AXI4_WRAP && !(t.len inside {1, 3, 7, 15})) return CAUSE_WRAP_LEN;
  if (t.burst == AXI4_WRAP && (t.addr % nbytes) != 0)      return CAUSE_WRAP_ALIGN;
  if (in_csr && (t.len != 0 || t.size != 2 || t.addr[1:0] != 2'b00)) return CAUSE_CSR_SHAPE;
  if (in_csr && !(t.addr[11:0] inside {CSR_OFF_ID, CSR_OFF_CTRL, CSR_OFF_STATUS,
                                      CSR_OFF_WR_CNT, CSR_OFF_RD_CNT, CSR_OFF_SCRATCH}))
                                                           return CAUSE_CSR_UNMAPPED;
  if (in_mem && t.dir == AXI4_WRITE && wr_protect)         return CAUSE_WR_PROTECT;
  return CAUSE_NONE;
endfunction

function automatic axi4_resp_e axi4_cause_to_resp(axi4_cause_e c);
  if (c == CAUSE_NONE)   return AXI4_OKAY;
  if (c == CAUSE_DECODE) return AXI4_DECERR;
  return AXI4_SLVERR;
endfunction
