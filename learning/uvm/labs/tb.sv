`timescale 1ns/1ps
`include "uvm_macros.svh"
`include "apb.sv"
package lab_pkg;
  import uvm_pkg::*;
  `include "agent.svh"
  `include "checks.svh"
  `include "scenarios.svh"
endpackage

module tb;
  import uvm_pkg::*;
  import lab_pkg::*;
  bit clk;
  int lab, fault;
  apb_if p(clk);
  apb_peripheral dut(p,fault);
  always #5 clk=!clk;
  initial begin
    if(!$value$plusargs("LAB=%d",lab)) lab=1;
    fault=$test$plusargs("FAULT") ? lab : 0;
    p.rst_n=0;
    repeat(3) @(negedge clk);
    p.rst_n=1;
  end
  initial begin
    uvm_config_db#(virtual apb_if)::set(null,"uvm_test_top","vif",p);
    run_test("learning_test");
  end
  always @(posedge clk)
    $display("PIN,%0d,%b,%b,%b,%b,%02h,%08h,%08h,%b,%b",
             $time,p.rst_n,p.sel,p.enable,p.wr,p.addr,p.wdata,p.rdata,p.ready,p.err);
  initial begin #5000; $fatal(1,"Test timed out");end
endmodule
