// UVM testbench file list (DUT + assertions + TB). UVM itself is supplied by
// the simulator (Questa: -L mtiUvm / +incdir+$UVM_HOME/src, see Makefile).
-f ${PROJ_ROOT}/rtl/rtl.f
-f ${PROJ_ROOT}/sva/sva.f
+incdir+${PROJ_ROOT}/tb/uvm/agent
+incdir+${PROJ_ROOT}/tb/uvm/env
+incdir+${PROJ_ROOT}/tb/uvm/seq
+incdir+${PROJ_ROOT}/tb/uvm/test
${PROJ_ROOT}/tb/uvm/agent/axi4_if.sv
${PROJ_ROOT}/tb/uvm/agent/axi4_agent_pkg.sv
${PROJ_ROOT}/tb/uvm/env/axi4_env_pkg.sv
${PROJ_ROOT}/tb/uvm/seq/axi4_seq_pkg.sv
${PROJ_ROOT}/tb/uvm/test/axi4_test_pkg.sv
${PROJ_ROOT}/tb/uvm/top/tb_top.sv
