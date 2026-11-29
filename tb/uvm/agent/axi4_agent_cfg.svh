// =============================================================================
// axi4_agent_cfg.svh - agent configuration
// =============================================================================
class axi4_agent_cfg extends uvm_object;

  virtual axi4_if         vif;
  uvm_active_passive_enum is_active = UVM_ACTIVE;

  // Driver behaviour
  int unsigned max_wr_outstanding = 8;   // bursts in flight per direction
  int unsigned max_rd_outstanding = 8;
  int unsigned bready_stall_pct   = 20;  // % of cycles BREADY is low
  int unsigned rready_stall_pct   = 20;  // % of cycles RREADY is low
  bit          allow_w_before_aw  = 1;   // honour item.w_first

  `uvm_object_utils_begin(axi4_agent_cfg)
    `uvm_field_enum(uvm_active_passive_enum, is_active, UVM_ALL_ON)
    `uvm_field_int(max_wr_outstanding, UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(max_rd_outstanding, UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(bready_stall_pct, UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(rready_stall_pct, UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(allow_w_before_aw, UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "axi4_agent_cfg");
    super.new(name);
  endfunction

endclass : axi4_agent_cfg
