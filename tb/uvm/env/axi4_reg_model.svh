// =============================================================================
// axi4_reg_model.svh - UVM register model (RAL) of the CSR block + SRAM
//
// Normally GENERATED from the register spec (IP-XACT / SystemRDL / IDS -
// you use Agnisys IDS at work). Hand-written here so every line can be read.
// =============================================================================

class axi4_reg_id extends uvm_reg;
  `uvm_object_utils(axi4_reg_id)
  rand uvm_reg_field id;
  function new(string name = "axi4_reg_id");
    super.new(name, 32, UVM_NO_COVERAGE);
  endfunction
  virtual function void build();
    id = uvm_reg_field::type_id::create("id");
    //        parent size lsb access volatile reset         has_reset is_rand individually_accessible
    id.configure(this, 32, 0, "RO", 0, 32'hA41D_0100, 1, 0, 1);
  endfunction
endclass

class axi4_reg_ctrl extends uvm_reg;
  `uvm_object_utils(axi4_reg_ctrl)
  rand uvm_reg_field wr_protect;
  rand uvm_reg_field cnt_clr;
  function new(string name = "axi4_reg_ctrl");
    super.new(name, 32, UVM_NO_COVERAGE);
  endfunction
  virtual function void build();
    wr_protect = uvm_reg_field::type_id::create("wr_protect");
    cnt_clr    = uvm_reg_field::type_id::create("cnt_clr");
    wr_protect.configure(this, 1, 0, "RW", 0, 1'b0, 1, 1, 0);
    // self-clearing trigger: writes act, reads always return 0
    cnt_clr.configure(this, 1, 1, "WO", 0, 1'b0, 1, 0, 0);
    cnt_clr.set_compare(UVM_NO_CHECK);   // the mirror would remember the 1 we wrote
  endfunction
endclass

class axi4_reg_status extends uvm_reg;
  `uvm_object_utils(axi4_reg_status)
  rand uvm_reg_field slverr_seen;
  rand uvm_reg_field decerr_seen;
  function new(string name = "axi4_reg_status");
    super.new(name, 32, UVM_NO_COVERAGE);
  endfunction
  virtual function void build();
    slverr_seen = uvm_reg_field::type_id::create("slverr_seen");
    decerr_seen = uvm_reg_field::type_id::create("decerr_seen");
    // volatile = 1: hardware sets these, the mirror cannot predict that
    slverr_seen.configure(this, 1, 0, "W1C", 1, 1'b0, 1, 0, 0);
    decerr_seen.configure(this, 1, 1, "W1C", 1, 1'b0, 1, 0, 0);
    slverr_seen.set_compare(UVM_NO_CHECK); // checked against the scoreboard model instead
    decerr_seen.set_compare(UVM_NO_CHECK);
  endfunction
endclass

class axi4_reg_counter extends uvm_reg;
  `uvm_object_utils(axi4_reg_counter)
  uvm_reg_field value;
  function new(string name = "axi4_reg_counter");
    super.new(name, 32, UVM_NO_COVERAGE);
  endfunction
  virtual function void build();
    value = uvm_reg_field::type_id::create("value");
    value.configure(this, 32, 0, "RO", 1, 32'h0, 1, 0, 1);
    value.set_compare(UVM_NO_CHECK);       // volatile: compared against the scoreboard
  endfunction
endclass

class axi4_reg_scratch extends uvm_reg;
  `uvm_object_utils(axi4_reg_scratch)
  rand uvm_reg_field value;
  function new(string name = "axi4_reg_scratch");
    super.new(name, 32, UVM_NO_COVERAGE);
  endfunction
  virtual function void build();
    value = uvm_reg_field::type_id::create("value");
    value.configure(this, 32, 0, "RW", 0, 32'h0, 1, 1, 1);
  endfunction
endclass

// -----------------------------------------------------------------------------
class axi4_mem_reg_block extends uvm_reg_block;
  `uvm_object_utils(axi4_mem_reg_block)

  rand axi4_reg_id      id;
  rand axi4_reg_ctrl    ctrl;
  rand axi4_reg_status  status;
  axi4_reg_counter      wr_cnt;
  axi4_reg_counter      rd_cnt;
  rand axi4_reg_scratch scratch;
  uvm_mem               sram;

  function new(string name = "axi4_mem_reg_block");
    super.new(name, UVM_NO_COVERAGE);
  endfunction

  // mem_words / csr_base come from the env cfg so the model follows the DUT
  function void build_model(int unsigned mem_words = 1024, bit [31:0] csr_base = 32'h0001_0000);
    id      = axi4_reg_id::type_id::create("id");
    ctrl    = axi4_reg_ctrl::type_id::create("ctrl");
    status  = axi4_reg_status::type_id::create("status");
    wr_cnt  = axi4_reg_counter::type_id::create("wr_cnt");
    rd_cnt  = axi4_reg_counter::type_id::create("rd_cnt");
    scratch = axi4_reg_scratch::type_id::create("scratch");
    foreach_reg_configure();

    sram = new("sram", mem_words, 32, "RW", UVM_NO_COVERAGE);
    sram.configure(this, "u_ram.mem");

    default_map = create_map("default_map", 0, 4, UVM_LITTLE_ENDIAN, 1);
    default_map.add_mem(sram,    32'h0);
    default_map.add_reg(id,      csr_base + 32'h000, "RO");
    default_map.add_reg(ctrl,    csr_base + 32'h004, "RW");
    default_map.add_reg(status,  csr_base + 32'h008, "RW");
    default_map.add_reg(wr_cnt,  csr_base + 32'h00C, "RO");
    default_map.add_reg(rd_cnt,  csr_base + 32'h010, "RO");
    default_map.add_reg(scratch, csr_base + 32'h014, "RW");

    // Backdoor paths (used by peek/poke; need +acc and UVM DPI in Questa)
    add_hdl_path("tb_top.dut");
    // ID is a constant in the RTL: no backdoor path
    ctrl.add_hdl_path_slice("u_csr.ctrl_wr_protect_q", 0, 1);
    status.add_hdl_path_slice("u_csr.st_slverr_q", 0, 1);
    status.add_hdl_path_slice("u_csr.st_decerr_q", 1, 1);
    wr_cnt.add_hdl_path_slice("u_csr.wr_cnt_q", 0, 32);
    rd_cnt.add_hdl_path_slice("u_csr.rd_cnt_q", 0, 32);
    scratch.add_hdl_path_slice("u_csr.scratch_q", 0, 32);

    // Built-in sequence exclusions (documented in docs/05)
    uvm_resource_db#(bit)::set({"REG::", ctrl.get_full_name()},   "NO_REG_BIT_BASH_TEST", 1, this);
    uvm_resource_db#(bit)::set({"REG::", status.get_full_name()}, "NO_REG_BIT_BASH_TEST", 1, this);
    uvm_resource_db#(bit)::set({"REG::", wr_cnt.get_full_name()}, "NO_REG_BIT_BASH_TEST", 1, this);
    uvm_resource_db#(bit)::set({"REG::", rd_cnt.get_full_name()}, "NO_REG_BIT_BASH_TEST", 1, this);
    uvm_resource_db#(bit)::set({"REG::", ctrl.get_full_name()},   "NO_REG_ACCESS_TEST", 1, this);
    uvm_resource_db#(bit)::set({"REG::", status.get_full_name()}, "NO_REG_ACCESS_TEST", 1, this);
    lock_model();
  endfunction

  local function void foreach_reg_configure();
    id.configure(this);      id.build();
    ctrl.configure(this);    ctrl.build();
    status.configure(this);  status.build();
    wr_cnt.configure(this);  wr_cnt.build();
    rd_cnt.configure(this);  rd_cnt.build();
    scratch.configure(this); scratch.build();
  endfunction

endclass : axi4_mem_reg_block
