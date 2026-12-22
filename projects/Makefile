# Run from the repository root with "make portfolio" or "make -C projects <name>".
IPS := async_fifo axis_packet_mux secded
SEEDS ?= 1 7 1234
JOBS ?= 2
BUILD := $(abspath ../sim_out/portfolio)
WAVE_ARG = $(if $(filter 1,$(WAVES)),+waves,)

.PHONY: all $(IPS) formal $(addprefix check-,$(IPS))
all: $(IPS) formal

$(addprefix check-,$(IPS)): check-%:
	@mkdir -p $(BUILD)/$*
	verilator --lint-only -Wall --top-module $* $*/rtl/*.sv
	yosys -ql $(BUILD)/$*/synth.log -p 'read_verilog -sv $*/rtl/*.sv; synth -top $*; check -assert; stat'

async_fifo: check-async_fifo
	verilator --cc --trace --exe --build -j $(JOBS) --assert -Wall --top-module $@ \
	  --Mdir $(BUILD)/$@ $@/rtl/*.sv $(CURDIR)/$@/tb/test.cpp
	@set -e; cd $(BUILD)/$@; for seed in $(SEEDS); do ./V$@ $$seed $(WAVE_ARG); done

axis_packet_mux secded: %: check-%
	verilator --binary --timing --unroll-count 8 --trace --assert -j $(JOBS) --top-module tb_$@ \
	  --Mdir $(BUILD)/$@ $@/rtl/*.sv $@/tb/tb_$@.sv
	@set -e; cd $(BUILD)/$@; for seed in $(SEEDS); do ./Vtb_$@ +seed=$$seed $(WAVE_ARG); done

formal:
	cd secded && yosys -s formal/prove.ys

.PHONY: first
WORD ?= 12345678
MASK ?= 1
first:
	@mkdir -p $(BUILD)/first
	verilator --binary --timing --trace -j $(JOBS) --top-module tb_first \
	  --Mdir $(BUILD)/first secded/rtl/secded.sv secded/tb/tb_first.sv
	cd $(BUILD)/first && ./Vtb_first +word=$(WORD) +mask=$(MASK)
