# =============================================================================
# axi4-ip-dv-signoff - top-level Makefile
#
#  Questa (licensed)                      Open-source / license-free
#  -----------------                      --------------------------
#  make compile      [COV=1]              make lint         Verilator -Wall
#  make sim TEST=... [SEED= WAVES= GUI=]  make smoke        directed TB, Verilator
#  make smoke SIM=questa                  make sv_check     slang: full UVM compile
#  make regress SUITE=nightly [COV=1]     make formal       SymbiYosys (OSS)
#  make cov_report                        make synth        Yosys area/flop count
#  make gui TEST=...                      make ai_selftest  AI tooling self-tests
#
#  Debug lab:   make bug BUG=03   |  make bug_list  |  make bug_revert
#  Portfolio: make design | make practice | make first | make portfolio | make debug_demo LAB=secded
#  Help:        make help
# =============================================================================
SHELL     := /bin/bash
PROJ_ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
export PROJ_ROOT

# ---------------- user knobs ----------------
TEST      ?= axi4_smoke_test
SEED      ?= 1
VERB      ?= UVM_LOW
COV       ?= 0
WAVES     ?= 0
GUI       ?= 0
PLUSARGS  ?=
SUITE     ?= smoke
JOBS      ?= 8
SIM       ?= verilator
OUT       ?= $(PROJ_ROOT)/sim_out

# ---------------- Questa / UVM ----------------
# Default: Questa's built-in UVM-1.2 (precompiled library 'mtiUvm').
# UVM_MODE=source compiles UVM from $(UVM_HOME) instead (any UVM version).
VSIM_BIN    := $(shell which vsim 2>/dev/null)
QUESTA_HOME ?= $(if $(VSIM_BIN),$(abspath $(dir $(VSIM_BIN))/..),)
UVM_MODE    ?= builtin
UVM_HOME    ?= $(QUESTA_HOME)/verilog_src/uvm-1.2/src

ifeq ($(UVM_MODE),source)
  UVM_VLOG := +incdir+$(UVM_HOME) $(UVM_HOME)/uvm_pkg.sv +define+UVM_NO_DPI
  UVM_VSIM :=
else
  UVM_VLOG := -L mtiUvm +incdir+$(UVM_HOME)
  UVM_VSIM := -L mtiUvm
endif

VLOG_OPTS := -sv -timescale 1ns/1ps -lint -suppress 2583 +define+QUESTA $(UVM_VLOG)
VOPT_ACC  := $(if $(filter 1,$(WAVES) $(GUI)),+acc=npr,+acc=r+/tb_top/dut)
VOPT_COV  := $(if $(filter 1,$(COV)),+cover=bcefst+/tb_top/dut,)
VOPT_OPTS := $(VOPT_ACC) $(VOPT_COV) -o tb_top_opt

RUN_DIR   := $(OUT)/runs/$(TEST)__$(SEED)
DO_CMDS   := $(if $(filter 1,$(WAVES)),log -r /*;,) $(if $(filter 1,$(COV)),coverage save -onexit $(RUN_DIR)/cov.ucdb;,) run -all; quit -f
VSIM_OPTS := -sv_seed $(SEED) +UVM_TESTNAME=$(TEST) +UVM_VERBOSITY=$(VERB) +UVM_NO_RELNOTES \
             $(if $(filter 1,$(COV)),-coverage,) -msgmode both $(UVM_VSIM) $(PLUSARGS)

.PHONY: help compile sim gui regress cov_report smoke lint sv_check formal formal_verific synth \
        bug bug_list bug_revert ai_selftest clean

help:
	@sed -n '2,15p' $(PROJ_ROOT)/Makefile | sed 's/^# \{0,1\}//'

# =============================================================================
# Questa flow
# =============================================================================
compile:
	@mkdir -p $(OUT)
	cd $(OUT) && (test -d work || vlib work) && \
	  vlog $(VLOG_OPTS) -f $(PROJ_ROOT)/tb/uvm/uvm_tb.f -l vlog.log && \
	  vopt tb_top $(VOPT_OPTS) -l vopt.log

sim: compile
	@mkdir -p $(RUN_DIR)
	cd $(OUT) && vsim -c tb_top_opt $(VSIM_OPTS) -l $(RUN_DIR)/sim.log -wlf $(RUN_DIR)/vsim.wlf -do "$(DO_CMDS)"
	@grep -E "TEST (PASSED|FAILED)|\*\* (Error|Fatal)" $(RUN_DIR)/sim.log | head -5 || true
	@echo "log: $(RUN_DIR)/sim.log"

gui: WAVES=1
gui: GUI=1
gui: compile
	@mkdir -p $(RUN_DIR)
	cd $(OUT) && vsim tb_top_opt $(VSIM_OPTS) -classdebug -uvmcontrol=all -assertdebug \
	  -l $(RUN_DIR)/sim.log -do $(PROJ_ROOT)/sim/questa/wave.do

regress:
	python3 $(PROJ_ROOT)/scripts/regress.py --suite $(SUITE) --jobs $(JOBS) $(if $(filter 1,$(COV)),--cov,) \
	  $(if $(PLUSARGS),--plusargs "$(PLUSARGS)",)

cov_report:
	@test -f $(PROJ_ROOT)/regress_out/latest/merged.ucdb || (echo "run 'make regress COV=1' first"; exit 1)
	vcover report -summary $(PROJ_ROOT)/regress_out/latest/merged.ucdb
	python3 $(PROJ_ROOT)/ai/cov_advisor.py $(PROJ_ROOT)/regress_out/latest/cov_functional.txt

# =============================================================================
# Smoke test (directed TB) - Verilator by default, Questa with SIM=questa
# =============================================================================
ifeq ($(SIM),questa)
smoke:
	@mkdir -p $(OUT)/smoke
	cd $(OUT)/smoke && (test -d work || vlib work) && \
	  vlog -sv -timescale 1ns/1ps -f $(PROJ_ROOT)/tb/smoke/smoke.f -l vlog.log && \
	  vsim -c tb_smoke +seed=$(SEED) -do "run -all; quit -f" -l sim.log
	@grep -E "SMOKE TEST|\*\* Error" $(OUT)/smoke/sim.log
else
smoke:
	@mkdir -p $(OUT)/verilator
	verilator --binary --timing --assert --trace -Wno-fatal -Wno-lint -Wno-style \
	  -Mdir $(OUT)/verilator -f $(PROJ_ROOT)/tb/smoke/smoke.f --top-module tb_smoke -j 4 >/dev/null
	cd $(OUT)/verilator && ./Vtb_smoke +seed=$(SEED) $(if $(filter 1,$(WAVES)),+vcd,) | tee smoke.log | grep -E "^---|ERROR|Error|SMOKE TEST"
	@grep -q "SMOKE TEST PASSED" $(OUT)/verilator/smoke.log
endif

# =============================================================================
# License-free quality gates
# =============================================================================
lint:
	verilator --lint-only -Wall $(PROJ_ROOT)/rtl/lint_waivers.vlt -f $(PROJ_ROOT)/rtl/rtl.f --top-module axi4_mem_slave
	@echo "LINT CLEAN"

sv_check:
	@test -n "$(UVM_SRC)" || (echo "set UVM_SRC=<uvm-core>/src  (git clone https://github.com/accellera-official/uvm-core)"; exit 1)
	python3 $(PROJ_ROOT)/scripts/sv_check.py --uvm-home $(UVM_SRC)
	python3 $(PROJ_ROOT)/scripts/sv_check.py --filelist $(PROJ_ROOT)/tb/smoke/smoke.f --top tb_smoke

formal:
	cd $(PROJ_ROOT)/formal && sby -f axi4_mem_slave_oss.sby $(TASKS)

formal_verific:
	cd $(PROJ_ROOT)/formal && sby -f axi4_mem_slave_verific.sby $(TASKS)

synth:
	yosys -p "read_verilog -sv $$(grep -v '^//' $(PROJ_ROOT)/rtl/rtl.f | sed 's|$${PROJ_ROOT}|$(PROJ_ROOT)|' | tr '\n' ' '); \
	  synth -top axi4_mem_slave; stat" | sed -n '/Printing statistics/,$$p' | grep -E 'Number of|DFF|cells'

# =============================================================================
# Debug lab
# =============================================================================
bug_list:
	python3 $(PROJ_ROOT)/debug_lab/inject.py list
bug:
	python3 $(PROJ_ROOT)/debug_lab/inject.py apply $(BUG)
bug_revert:
	python3 $(PROJ_ROOT)/debug_lab/inject.py revert

ai_selftest:
	python3 $(PROJ_ROOT)/ai/triage.py --selftest
	python3 $(PROJ_ROOT)/ai/cov_advisor.py $(PROJ_ROOT)/ai/examples/cov_functional_sample.txt > /dev/null && echo "cov_advisor: OK"

clean:
	@test -n "$(PROJ_ROOT)" && test -f "$(PROJ_ROOT)/Makefile" || (echo "refusing to clean: PROJ_ROOT not set"; exit 1)
	rm -rf "$(PROJ_ROOT)/sim_out" "$(PROJ_ROOT)/regress_out" $(PROJ_ROOT)/formal/axi4_mem_slave_oss_* \
	  $(PROJ_ROOT)/formal/axi4_mem_slave_verific_* transcript vsim.wlf *.vcd

# Independent labs and regression for the three companion IPs.
.PHONY: first portfolio secded axis_packet_mux async_fifo ecc_proof debug_demo
first portfolio secded axis_packet_mux async_fifo:
	$(MAKE) -C projects $(if $(filter portfolio,$@),all,$@)

ecc_proof:
	$(MAKE) -C projects formal

debug_demo:
	python3 learning/debug.py $(or $(LAB),secded)

# Practice files survive make clean. "make practice" never overwrites a draft.
STEP ?= 0
DESIGN_SRC := learning/design/reference.sv
DESIGN_OUT := $(PROJ_ROOT)/sim_out/design
.PHONY: practice try design
practice:
	@mkdir -p practice
	@test -e practice/my_rtl.sv || cp learning/design/starter.sv practice/my_rtl.sv
	@echo 'Edit practice/my_rtl.sv and run make try STEP=1'

try: DESIGN_SRC := practice/my_rtl.sv
try: DESIGN_OUT := $(PROJ_ROOT)/sim_out/practice
try: practice
design try:
	@mkdir -p $(DESIGN_OUT)
	verilator --binary --timing --trace -j 2 --top-module tb_design \
	  --Mdir $(DESIGN_OUT) $(DESIGN_SRC) learning/design/tb_design.sv
	cd $(DESIGN_OUT) && ./Vtb_design +step=$(STEP)
	yosys -ql $(DESIGN_OUT)/synth.log -p 'read_verilog -sv $(DESIGN_SRC); synth; check -assert; stat'
