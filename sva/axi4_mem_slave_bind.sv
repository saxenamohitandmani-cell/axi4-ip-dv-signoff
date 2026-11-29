// =============================================================================
// axi4_mem_slave_bind.sv
// Attaches the white-box assertion module to EVERY instance of
// axi4_mem_slave, without modifying the RTL. Port connections are resolved
// inside the DUT's scope, so internal names (u_wr_ctrl.state_q, ...) work.
// =============================================================================
bind axi4_mem_slave axi4_mem_slave_sva #(
  .ID_W        (ID_W),
  .OUTSTANDING (OUTSTANDING)
) u_wb_sva (
  .aclk          (aclk),
  .aresetn       (aresetn),
  .s_axi_awvalid (s_axi_awvalid),
  .s_axi_awready (s_axi_awready),
  .s_axi_arvalid (s_axi_arvalid),
  .s_axi_arready (s_axi_arready),
  .s_axi_wready  (s_axi_wready),
  .s_axi_bvalid  (s_axi_bvalid),
  .s_axi_bresp   (s_axi_bresp),
  .s_axi_rvalid  (s_axi_rvalid),
  .s_axi_rready  (s_axi_rready),
  .s_axi_rresp   (s_axi_rresp),
  .s_axi_rdata   (s_axi_rdata),
  .aw_full       (aw_full),
  .aw_empty      (aw_empty),
  .aw_count      (aw_count),
  .ar_full       (ar_full),
  .ar_empty      (ar_empty),
  .ar_count      (ar_count),
  .wr_state      (u_wr_ctrl.state_q),
  .wr_beat       (u_wr_ctrl.beat_q),
  .wr_len        (u_wr_ctrl.len_q),
  .wr_cause      (u_wr_ctrl.cause_q),
  .wr_is_mem     (u_wr_ctrl.is_mem_q),
  .mem_we        (mem_we),
  .csr_we        (csr_we),
  .mem_waddr_lsb (10'(mem_waddr)),
  .rd_state      (u_rd_ctrl.state_q),
  .rd_beat       (u_rd_ctrl.beat_q),
  .rd_len        (u_rd_ctrl.len_q),
  .rd_done       (u_rd_ctrl.done_q),
  .rd_cause      (u_rd_ctrl.cause_q),
  .mem_raddr_lsb (10'(mem_raddr)),
  .wr_protect    (wr_protect),
  .wr_cnt        (u_csr.wr_cnt_q),
  .rd_cnt        (u_csr.rd_cnt_q),
  .ev_wr_ok      (ev_wr_ok),
  .ev_rd_ok      (ev_rd_ok),
  .cnt_clr       (u_csr.cnt_clr)
);
