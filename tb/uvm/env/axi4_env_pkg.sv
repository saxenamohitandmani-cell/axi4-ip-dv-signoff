// =============================================================================
// axi4_env_pkg.sv - DUT-specific environment: scoreboard, coverage, RAL
// =============================================================================
package axi4_env_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import axi4_agent_pkg::*;

  `include "axi4_env_cfg.svh"
  `include "axi4_ref_model.svh"
  `include "axi4_scoreboard.svh"
  `include "axi4_coverage.svh"
  `include "axi4_reg_model.svh"
  `include "axi4_reg_adapter.svh"
  `include "axi4_env.svh"
endpackage : axi4_env_pkg
