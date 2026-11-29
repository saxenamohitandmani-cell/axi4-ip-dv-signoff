// =============================================================================
// axi4_env.svh
//
//   +------------------------------- axi4_env ------------------------------+
//   |  agent(sqr, drv, mon) --ap_start--> scoreboard.start_imp              |
//   |                       --ap-------> scoreboard.done_imp                |
//   |                       --ap-------> coverage                           |
//   |                       --ap-------> csr_filter --> reg predictor --> ral|
//   +-----------------------------------------------------------------------+
// =============================================================================
class axi4_env extends uvm_env;
  `uvm_component_utils(axi4_env)

  axi4_env_cfg                        cfg;
  axi4_agent                          agent;
  axi4_scoreboard                     sb;
  axi4_coverage                       cov;
  axi4_mem_reg_block                  ral;
  axi4_reg_adapter                    adapter;
  axi4_csr_filter                     csr_filter;
  uvm_reg_predictor #(axi4_seq_item)  predictor;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(axi4_env_cfg)::get(this, "", "env_cfg", cfg))
      `uvm_fatal("NOCFG", "axi4_env_cfg not found")
    uvm_config_db#(axi4_agent_cfg)::set(this, "agent*", "cfg", cfg.agent_cfg);

    agent = axi4_agent::type_id::create("agent", this);
    if (cfg.en_scoreboard) begin
      sb = axi4_scoreboard::type_id::create("sb", this);
      sb.cfg = cfg;
    end
    if (cfg.en_coverage) begin
      cov = axi4_coverage::type_id::create("cov", this);
      cov.cfg = cfg;
    end

    // Register model
    if (ral == null) begin
      ral = axi4_mem_reg_block::type_id::create("ral");
      ral.build_model(cfg.mem_bytes / 4, cfg.csr_base);
    end
    adapter    = axi4_reg_adapter::type_id::create("adapter");
    csr_filter = axi4_csr_filter::type_id::create("csr_filter", this);
    csr_filter.cfg = cfg;
    predictor  = uvm_reg_predictor#(axi4_seq_item)::type_id::create("predictor", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    if (sb != null) begin
      agent.mon.ap_start.connect(sb.start_imp);
      agent.mon.ap.connect(sb.done_imp);
    end
    if (cov != null) agent.mon.ap.connect(cov.analysis_export);

    // RAL: frontdoor through the agent, explicit prediction from the monitor
    if (agent.sqr != null) ral.default_map.set_sequencer(agent.sqr, adapter);
    ral.default_map.set_auto_predict(0);
    predictor.map     = ral.default_map;
    predictor.adapter = adapter;
    agent.mon.ap.connect(csr_filter.analysis_export);
    csr_filter.ap.connect(predictor.bus_in);
  endfunction

endclass : axi4_env
