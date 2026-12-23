#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
: "${UVM_HOME:?Set UVM_HOME to the Accellera library folder containing src}"
test -f "$UVM_HOME/src/uvm_pkg.sv"
verilator --binary --timing --timescale 1ns/1ps -j 4 --output-groups 16 \
  -Wno-fatal -Wno-TIMESCALEMOD -Wno-WIDTHTRUNC -Wno-WIDTHEXPAND \
  -Wno-CASTCONST -Wno-IGNOREDRETURN -Wno-RANDC \
  -DUVM_NO_DPI -I"$UVM_HOME/src" -I. "$UVM_HOME/src/uvm_pkg.sv" tb.sv \
  --top-module tb --Mdir obj_dir -CFLAGS '-std=c++20' \
  -MAKEFLAGS 'OPT_FAST=-O0 OPT_SLOW=-O0'
