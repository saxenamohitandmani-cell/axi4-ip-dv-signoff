// =============================================================================
// axi4_tests.svh - test library
//
// Most tests are the SAME random sequence with a different knob PROFILE.
// That is deliberate: in industry you get coverage from a few powerful,
// well-constrained random sequences + targeted directed sequences for the
// corners random cannot reach in reasonable time.
//
// Run any test:  make sim TEST=axi4_wrap_test SEED=123
// =============================================================================

class axi4_base_test extends uvm_test;
  `uvm_component_utils(axi4_base_test)

  axi4_env     env;
  axi4_env_cfg cfg;
  axi4_knobs   knobs;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  // Override in derived tests to set a knob profile (command line still wins)
  virtual function void set_knobs(axi4_knobs k);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    cfg = axi4_env_cfg::type_id::create("cfg");
    if (!uvm_config_db#(virtual axi4_if)::get(this, "", "vif", cfg.agent_cfg.vif))
      `uvm_fatal("NOVIF", "virtual axi4_if not set by tb_top")
    void'(uvm_config_db#(int unsigned)::get(this, "", "mem_bytes", cfg.mem_bytes));
    void'(uvm_config_db#(int unsigned)::get(this, "", "outstanding", cfg.outstanding));
    cfg.mem_init_zero = !$test$plusargs("NO_MEM_INIT");

    knobs = axi4_knobs::type_id::create("knobs");
    set_knobs(knobs);
    knobs.load_plusargs();
    cfg.agent_cfg.bready_stall_pct   = knobs.bready_stall_pct;
    cfg.agent_cfg.rready_stall_pct   = knobs.rready_stall_pct;
    cfg.agent_cfg.max_wr_outstanding = knobs.max_outstanding;
    cfg.agent_cfg.max_rd_outstanding = knobs.max_outstanding;

    uvm_config_db#(axi4_env_cfg)::set(null, "*", "env_cfg", cfg);
    uvm_config_db#(axi4_knobs)::set(null, "*", "knobs", knobs);
    env = axi4_env::type_id::create("env", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    uvm_config_db#(axi4_mem_reg_block)::set(null, "*", "ral", env.ral);
    uvm_config_db#(axi4_scoreboard)::set(null, "*", "sb", env.sb);
  endfunction

  function void end_of_elaboration_phase(uvm_phase phase);
    `uvm_info("TEST", {"knobs: ", knobs.convert2string()}, UVM_LOW)
    if (uvm_report_enabled(UVM_HIGH, UVM_INFO, "TOPO")) uvm_top.print_topology();
  endfunction

  // The stimulus of the test
  virtual task main_body();
    axi4_rand_seq s = axi4_rand_seq::type_id::create("rand");
    s.start(env.agent.sqr);
  endtask

  task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    wait (cfg.agent_cfg.vif.aresetn === 1'b1);
    repeat (5) @(posedge cfg.agent_cfg.vif.aclk);
    main_body();
    repeat (50) @(posedge cfg.agent_cfg.vif.aclk);   // drain
    phase.drop_objection(this);
  endtask

  // Single, grep-able verdict line used by scripts/regress.py
  function void report_phase(uvm_phase phase);
    uvm_report_server rs = uvm_report_server::get_server();
    int n_err   = rs.get_severity_count(UVM_ERROR);
    int n_fatal = rs.get_severity_count(UVM_FATAL);
    if (n_err == 0 && n_fatal == 0)
      `uvm_info("RESULT", "** TEST PASSED **", UVM_NONE)
    else
      `uvm_info("RESULT", $sformatf("** TEST FAILED ** (UVM_ERROR=%0d UVM_FATAL=%0d)", n_err, n_fatal), UVM_NONE)
  endfunction

endclass : axi4_base_test

// -----------------------------------------------------------------------------
class axi4_smoke_test extends axi4_base_test;
  `uvm_component_utils(axi4_smoke_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task main_body();
    axi4_wr_rd_check_seq s = axi4_wr_rd_check_seq::type_id::create("wr_rd");
    axi4_csr_basic_seq   c = axi4_csr_basic_seq::type_id::create("csr");
    s.start(env.agent.sqr);
    c.start(env.agent.sqr);
  endtask
endclass

// -----------------------------------------------------------------------------
class axi4_rand_test extends axi4_base_test;
  `uvm_component_utils(axi4_rand_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
endclass

class axi4_wrap_test extends axi4_base_test;
  `uvm_component_utils(axi4_wrap_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void set_knobs(axi4_knobs k);
    k.w_wrap = 80; k.w_incr = 15; k.w_fixed = 5; k.w_size0 = 30; k.w_size1 = 30; k.w_size2 = 40;
  endfunction
endclass

class axi4_fixed_test extends axi4_base_test;
  `uvm_component_utils(axi4_fixed_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void set_knobs(axi4_knobs k);
    k.w_fixed = 80; k.w_incr = 15; k.w_wrap = 5;
  endfunction
endclass

class axi4_narrow_test extends axi4_base_test;
  `uvm_component_utils(axi4_narrow_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void set_knobs(axi4_knobs k);
    k.w_size0 = 45; k.w_size1 = 45; k.w_size2 = 10; k.unaligned_pct = 60; k.rand_strb_pct = 60;
  endfunction
endclass

class axi4_long_burst_test extends axi4_base_test;
  `uvm_component_utils(axi4_long_burst_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void set_knobs(axi4_knobs k);
    k.num_txn = 80; k.w_incr = 90; k.w_fixed = 5; k.w_wrap = 5;
    k.w_len_1 = 2; k.w_len_2_4 = 3; k.w_len_5_16 = 10; k.w_len_17_64 = 40; k.w_len_65_256 = 45;
  endfunction
endclass

class axi4_backpressure_test extends axi4_base_test;
  `uvm_component_utils(axi4_backpressure_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void set_knobs(axi4_knobs k);
    k.bready_stall_pct = 80; k.rready_stall_pct = 80; k.max_delay = 8; k.w_first_pct = 30;
  endfunction
endclass

class axi4_collision_test extends axi4_base_test;
  `uvm_component_utils(axi4_collision_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void set_knobs(axi4_knobs k);
    k.hot_pct = 90; k.num_txn = 400; k.max_delay = 1;
  endfunction
endclass

// -----------------------------------------------------------------------------
class axi4_corner_test extends axi4_base_test;
  `uvm_component_utils(axi4_corner_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task main_body();
    axi4_corner_seq s = axi4_corner_seq::type_id::create("corner");
    s.start(env.agent.sqr);
  endtask
endclass

class axi4_err_test extends axi4_base_test;
  `uvm_component_utils(axi4_err_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task main_body();
    axi4_err_seq  e = axi4_err_seq::type_id::create("err");
    axi4_rand_seq r = axi4_rand_seq::type_id::create("rand");
    r.num_txn = 50;
    e.start(env.agent.sqr);
    r.start(env.agent.sqr);   // the DUT must still work after errors
    e.start(env.agent.sqr);
  endtask
endclass

class axi4_outstanding_test extends axi4_base_test;
  `uvm_component_utils(axi4_outstanding_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void set_knobs(axi4_knobs k);
    k.bready_stall_pct = 60; k.rready_stall_pct = 60; k.max_outstanding = 16;
  endfunction
  virtual task main_body();
    axi4_outstanding_seq s = axi4_outstanding_seq::type_id::create("outst");
    s.start(env.agent.sqr);
  endtask
endclass

class axi4_wr_protect_test extends axi4_base_test;
  `uvm_component_utils(axi4_wr_protect_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task main_body();
    axi4_wr_protect_seq s = axi4_wr_protect_seq::type_id::create("prot");
    s.start(env.agent.sqr);
  endtask
endclass

// -----------------------------------------------------------------------------
// Register tests (built-in UVM register sequences + our own)
// -----------------------------------------------------------------------------
class axi4_csr_test extends axi4_base_test;
  `uvm_component_utils(axi4_csr_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task main_body();
    axi4_csr_basic_seq    b = axi4_csr_basic_seq::type_id::create("basic");
    axi4_csr_counters_seq c = axi4_csr_counters_seq::type_id::create("counters");
    b.start(env.agent.sqr);
    c.start(env.agent.sqr);
  endtask
endclass

class axi4_csr_hw_reset_test extends axi4_base_test;
  `uvm_component_utils(axi4_csr_hw_reset_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task main_body();
    uvm_reg_hw_reset_seq s = uvm_reg_hw_reset_seq::type_id::create("hw_reset");
    s.model = env.ral;
    s.start(null);
  endtask
endclass

class axi4_csr_bit_bash_test extends axi4_base_test;
  `uvm_component_utils(axi4_csr_bit_bash_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task main_body();
    uvm_reg_bit_bash_seq s = uvm_reg_bit_bash_seq::type_id::create("bit_bash");
    s.model = env.ral;
    s.start(null);
  endtask
endclass

class axi4_mem_walk_test extends axi4_base_test;
  `uvm_component_utils(axi4_mem_walk_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task main_body();
    uvm_mem_walk_seq s = uvm_mem_walk_seq::type_id::create("walk");
    s.model = env.ral;
    s.start(null);
  endtask
endclass

// -----------------------------------------------------------------------------
class axi4_stress_test extends axi4_base_test;
  `uvm_component_utils(axi4_stress_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void set_knobs(axi4_knobs k);
    k.num_txn = 2000; k.hot_pct = 20; k.w_first_pct = 20; k.bready_stall_pct = 40; k.rready_stall_pct = 40;
  endfunction
  virtual task main_body();
    axi4_rand_seq         r = axi4_rand_seq::type_id::create("rand");
    axi4_csr_counters_seq c = axi4_csr_counters_seq::type_id::create("counters");
    axi4_corner_seq       k = axi4_corner_seq::type_id::create("corner");
    k.start(env.agent.sqr);
    r.start(env.agent.sqr);
    c.start(env.agent.sqr);
  endtask
endclass
