// =============================================================================
// axi4_env_cfg.svh - environment configuration (DUT knowledge lives here)
// =============================================================================
class axi4_env_cfg extends uvm_object;

  axi4_agent_cfg agent_cfg;

  // DUT memory map - must match the tb_top DUT parameters
  int unsigned  mem_bytes     = 4096;            // 2**MEM_ADDR_W
  bit [31:0]    csr_base      = 32'h0001_0000;
  int unsigned  outstanding   = 4;               // DUT FIFO depth

  // Checking / coverage switches
  bit           en_scoreboard = 1;
  bit           en_coverage   = 1;
  bit           mem_init_zero = 1;               // tb_top zero-fills the SRAM at t=0

  `uvm_object_utils_begin(axi4_env_cfg)
    `uvm_field_object(agent_cfg, UVM_ALL_ON)
    `uvm_field_int(mem_bytes, UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(csr_base, UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(outstanding, UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(en_scoreboard, UVM_ALL_ON)
    `uvm_field_int(en_coverage, UVM_ALL_ON)
    `uvm_field_int(mem_init_zero, UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "axi4_env_cfg");
    super.new(name);
    agent_cfg = axi4_agent_cfg::type_id::create("agent_cfg");
  endfunction

endclass : axi4_env_cfg
