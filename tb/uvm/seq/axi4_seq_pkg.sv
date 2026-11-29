// =============================================================================
// axi4_seq_pkg.sv - knobs + sequence library
// =============================================================================
package axi4_seq_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import axi4_agent_pkg::*;
  import axi4_env_pkg::*;

  `include "axi4_knobs.svh"
  `include "axi4_base_seq.svh"
  `include "axi4_seqs.svh"
endpackage : axi4_seq_pkg
