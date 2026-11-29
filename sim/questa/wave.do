# =============================================================================
# wave.do - Questa GUI setup (make gui TEST=... SEED=...)
# Groups follow the AXI channels; white-box signals underneath.
# =============================================================================
log -r /*

add wave -noupdate -divider {Clock / reset}
add wave -noupdate /tb_top/aclk /tb_top/aresetn /tb_top/axi/chk_master_legal

add wave -noupdate -divider {AW}
add wave -noupdate -radix hex /tb_top/axi/awvalid /tb_top/axi/awready /tb_top/axi/awid \
    /tb_top/axi/awaddr -radix unsigned /tb_top/axi/awlen /tb_top/axi/awsize /tb_top/axi/awburst
add wave -noupdate -divider {W}
add wave -noupdate -radix hex /tb_top/axi/wvalid /tb_top/axi/wready /tb_top/axi/wdata /tb_top/axi/wstrb /tb_top/axi/wlast
add wave -noupdate -divider {B}
add wave -noupdate -radix hex /tb_top/axi/bvalid /tb_top/axi/bready /tb_top/axi/bid /tb_top/axi/bresp
add wave -noupdate -divider {AR}
add wave -noupdate -radix hex /tb_top/axi/arvalid /tb_top/axi/arready /tb_top/axi/arid \
    /tb_top/axi/araddr -radix unsigned /tb_top/axi/arlen /tb_top/axi/arsize /tb_top/axi/arburst
add wave -noupdate -divider {R}
add wave -noupdate -radix hex /tb_top/axi/rvalid /tb_top/axi/rready /tb_top/axi/rid /tb_top/axi/rdata \
    /tb_top/axi/rresp /tb_top/axi/rlast

add wave -noupdate -divider {DUT: FIFOs}
add wave -noupdate -radix unsigned /tb_top/dut/aw_count /tb_top/dut/aw_full /tb_top/dut/ar_count /tb_top/dut/ar_full
add wave -noupdate -divider {DUT: write controller}
add wave -noupdate -radix hex /tb_top/dut/u_wr_ctrl/state_q /tb_top/dut/u_wr_ctrl/addr_q \
    -radix unsigned /tb_top/dut/u_wr_ctrl/beat_q /tb_top/dut/u_wr_ctrl/len_q /tb_top/dut/u_wr_ctrl/cause_q \
    -radix hex /tb_top/dut/mem_we /tb_top/dut/mem_waddr /tb_top/dut/mem_wbe
add wave -noupdate -divider {DUT: read controller}
add wave -noupdate -radix hex /tb_top/dut/u_rd_ctrl/state_q /tb_top/dut/u_rd_ctrl/addr_q \
    -radix unsigned /tb_top/dut/u_rd_ctrl/beat_q /tb_top/dut/u_rd_ctrl/len_q /tb_top/dut/u_rd_ctrl/done_q \
    /tb_top/dut/u_rd_ctrl/cause_q
add wave -noupdate -divider {DUT: CSR}
add wave -noupdate -radix hex /tb_top/dut/u_csr/ctrl_wr_protect_q /tb_top/dut/u_csr/st_slverr_q \
    /tb_top/dut/u_csr/st_decerr_q -radix unsigned /tb_top/dut/u_csr/wr_cnt_q /tb_top/dut/u_csr/rd_cnt_q

configure wave -namecolwidth 260 -valuecolwidth 110 -timelineunits ns
# Assertions window: View > Coverage > Assertions; failed ones are red in the wave
view assertions
run -all
wave zoom full
