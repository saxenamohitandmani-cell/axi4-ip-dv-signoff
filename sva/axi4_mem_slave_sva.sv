// =============================================================================
// axi4_mem_slave_sva.sv
//
// WHITE-BOX assertions for axi4_mem_slave. These look *inside* the design
// (FIFO flags, controller state, CSR registers) and are attached with 'bind'
// (see axi4_mem_slave_bind.sv), so the RTL source stays untouched.
//
// Black-box (interface) rules live in axi4_protocol_checker.sv.
//
// Why both? Black-box checks tell you THAT something went wrong on the bus;
// white-box checks fire closer to the root cause (often many cycles earlier),
// which is what makes debug fast.
// =============================================================================
`default_nettype none

module axi4_mem_slave_sva #(
  parameter int ID_W        = 4,
  parameter int OUTSTANDING = 4
) (
  input wire logic        aclk,
  input wire logic        aresetn,
  // top-level ports
  input wire logic        s_axi_awvalid,
  input wire logic        s_axi_awready,
  input wire logic        s_axi_arvalid,
  input wire logic        s_axi_arready,
  input wire logic        s_axi_wready,
  input wire logic        s_axi_bvalid,
  input wire logic [1:0]  s_axi_bresp,
  input wire logic        s_axi_rvalid,
  input wire logic        s_axi_rready,
  input wire logic [1:0]  s_axi_rresp,
  input wire logic [31:0] s_axi_rdata,
  // FIFO internals
  input wire logic        aw_full,
  input wire logic        aw_empty,
  input wire logic [$clog2(OUTSTANDING):0] aw_count,
  input wire logic        ar_full,
  input wire logic        ar_empty,
  input wire logic [$clog2(OUTSTANDING):0] ar_count,
  // write controller internals
  input wire logic [1:0]  wr_state,
  input wire logic [7:0]  wr_beat,
  input wire logic [7:0]  wr_len,
  input wire logic [3:0]  wr_cause,
  input wire logic        wr_is_mem,
  input wire logic        mem_we,
  input wire logic        csr_we,
  input wire logic [9:0]  mem_waddr_lsb,   // low bits only (generic)
  // read controller internals
  input wire logic        rd_state,
  input wire logic [7:0]  rd_beat,
  input wire logic [7:0]  rd_len,
  input wire logic        rd_done,
  input wire logic [3:0]  rd_cause,
  input wire logic [9:0]  mem_raddr_lsb,
  // CSR internals
  input wire logic        wr_protect,
  input wire logic [31:0] wr_cnt,
  input wire logic [31:0] rd_cnt,
  input wire logic        ev_wr_ok,
  input wire logic        ev_rd_ok,
  input wire logic        cnt_clr
);

  localparam logic [1:0] W_IDLE = 2'd0, W_DATA = 2'd1, W_RESP = 2'd2;
  localparam logic       R_IDLE = 1'b0, R_DATA = 1'b1;

  // ---------------------------------------------------------------------------
  // FIFOs
  // ---------------------------------------------------------------------------
  WB_AW_READY_IFF_NOT_FULL: assert property (@(posedge aclk) disable iff (!aresetn)
    s_axi_awready == !aw_full)
    else $error("WB_AW_READY_IFF_NOT_FULL: AWREADY must be !aw_full");

  WB_AR_READY_IFF_NOT_FULL: assert property (@(posedge aclk) disable iff (!aresetn)
    s_axi_arready == !ar_full)
    else $error("WB_AR_READY_IFF_NOT_FULL: ARREADY must be !ar_full");

  WB_AW_COUNT_RANGE: assert property (@(posedge aclk) disable iff (!aresetn)
    aw_count <= OUTSTANDING && (aw_full == (aw_count == OUTSTANDING)) && (aw_empty == (aw_count == 0)))
    else $error("WB_AW_COUNT_RANGE: AW FIFO count/flags inconsistent (count=%0d)", aw_count);

  WB_AR_COUNT_RANGE: assert property (@(posedge aclk) disable iff (!aresetn)
    ar_count <= OUTSTANDING && (ar_full == (ar_count == OUTSTANDING)) && (ar_empty == (ar_count == 0)))
    else $error("WB_AR_COUNT_RANGE: AR FIFO count/flags inconsistent (count=%0d)", ar_count);

  // ---------------------------------------------------------------------------
  // Write controller
  // ---------------------------------------------------------------------------
  WB_WR_STATE_LEGAL: assert property (@(posedge aclk) disable iff (!aresetn)
    wr_state == W_IDLE || wr_state == W_DATA || wr_state == W_RESP)
    else $error("WB_WR_STATE_LEGAL: illegal write FSM state %0d", wr_state);

  WB_WREADY_ONLY_IN_DATA: assert property (@(posedge aclk) disable iff (!aresetn)
    s_axi_wready |-> wr_state == W_DATA)
    else $error("WB_WREADY_ONLY_IN_DATA");

  WB_BVALID_ONLY_IN_RESP: assert property (@(posedge aclk) disable iff (!aresetn)
    s_axi_bvalid == (wr_state == W_RESP))
    else $error("WB_BVALID_ONLY_IN_RESP");

  WB_WR_BEAT_BOUND: assert property (@(posedge aclk) disable iff (!aresetn)
    wr_state == W_DATA |-> wr_beat <= wr_len)
    else $error("WB_WR_BEAT_BOUND: beat %0d > len %0d", wr_beat, wr_len);

  WB_NO_MEM_WRITE_ON_ERROR: assert property (@(posedge aclk) disable iff (!aresetn)
    mem_we |-> (wr_cause == 4'd0) && wr_is_mem)
    else $error("WB_NO_MEM_WRITE_ON_ERROR: memory written by an erroring/non-memory burst");

  WB_NO_MEM_WRITE_WHEN_PROTECTED: assert property (@(posedge aclk) disable iff (!aresetn)
    mem_we |-> !wr_protect)
    else $error("WB_NO_MEM_WRITE_WHEN_PROTECTED");

  WB_MEM_CSR_EXCLUSIVE: assert property (@(posedge aclk) disable iff (!aresetn)
    !(mem_we && csr_we))
    else $error("WB_MEM_CSR_EXCLUSIVE: memory and CSR written in the same cycle");

  WB_BRESP_MATCHES_CAUSE: assert property (@(posedge aclk) disable iff (!aresetn)
    s_axi_bvalid |-> s_axi_bresp == ((wr_cause == 4'd0) ? 2'b00 : (wr_cause == 4'd1) ? 2'b11 : 2'b10))
    else $error("WB_BRESP_MATCHES_CAUSE: BRESP %b vs cause %0d", s_axi_bresp, wr_cause);

  // ---------------------------------------------------------------------------
  // Read controller
  // ---------------------------------------------------------------------------
  WB_RD_BEAT_BOUND: assert property (@(posedge aclk) disable iff (!aresetn)
    rd_state == R_DATA && !rd_done |-> rd_beat <= rd_len)
    else $error("WB_RD_BEAT_BOUND: beat %0d > len %0d", rd_beat, rd_len);

  WB_RVALID_ONLY_IN_DATA: assert property (@(posedge aclk) disable iff (!aresetn)
    s_axi_rvalid |-> rd_state == R_DATA)
    else $error("WB_RVALID_ONLY_IN_DATA");

  WB_ERR_RDATA_ZERO: assert property (@(posedge aclk) disable iff (!aresetn)
    s_axi_rvalid && s_axi_rresp != 2'b00 |-> s_axi_rdata == 32'd0)
    else $error("WB_ERR_RDATA_ZERO: error beat must return RDATA=0");

  WB_RRESP_MATCHES_CAUSE: assert property (@(posedge aclk) disable iff (!aresetn)
    s_axi_rvalid |-> s_axi_rresp == ((rd_cause == 4'd0) ? 2'b00 : (rd_cause == 4'd1) ? 2'b11 : 2'b10))
    else $error("WB_RRESP_MATCHES_CAUSE");

  // ---------------------------------------------------------------------------
  // CSR counters
  // ---------------------------------------------------------------------------
  WB_WR_CNT_STEP: assert property (@(posedge aclk) disable iff (!aresetn)
    1'b1 |=> (wr_cnt == 32'd0 && $past(cnt_clr)) ||
             (wr_cnt == $past(wr_cnt) + 32'd1 && $past(ev_wr_ok)) ||
             (wr_cnt == $past(wr_cnt) && !$past(ev_wr_ok) && !$past(cnt_clr)))
    else $error("WB_WR_CNT_STEP: WR_CNT changed illegally");

  WB_RD_CNT_STEP: assert property (@(posedge aclk) disable iff (!aresetn)
    1'b1 |=> (rd_cnt == 32'd0 && $past(cnt_clr)) ||
             (rd_cnt == $past(rd_cnt) + 32'd1 && $past(ev_rd_ok)) ||
             (rd_cnt == $past(rd_cnt) && !$past(ev_rd_ok) && !$past(cnt_clr)))
    else $error("WB_RD_CNT_STEP: RD_CNT changed illegally");

  // The two properties above allow "+1" OR "clear"; the SPEC says clear wins
  // when both happen in the same cycle. Without this property a priority bug
  // passes every check (found while building the debug lab - bug 09).
  WB_CNT_CLR_PRIORITY: assert property (@(posedge aclk) disable iff (!aresetn)
    cnt_clr |=> wr_cnt == 32'd0 && rd_cnt == 32'd0)
    else $error("WB_CNT_CLR_PRIORITY: CNT_CLR must win over a same-cycle increment");

  // ---------------------------------------------------------------------------
  // Corner-case covers (white-box) - these are the scenarios a random test
  // must hit before you can call the design verified.
  // ---------------------------------------------------------------------------
  WB_COV_AW_FIFO_FULL:     cover property (@(posedge aclk) disable iff (!aresetn) aw_full);
  WB_COV_AR_FIFO_FULL:     cover property (@(posedge aclk) disable iff (!aresetn) ar_full);
  WB_COV_AW_FULL_PUSH:     cover property (@(posedge aclk) disable iff (!aresetn) aw_full && s_axi_awvalid);
  WB_COV_CLR_WITH_INCR:    cover property (@(posedge aclk) disable iff (!aresetn) cnt_clr && (ev_wr_ok || ev_rd_ok));
  WB_COV_RW_SAME_WORD:     cover property (@(posedge aclk) disable iff (!aresetn)
                             mem_we && rd_state == R_DATA && (mem_waddr_lsb == mem_raddr_lsb));
  WB_COV_PROTECT_ERR:      cover property (@(posedge aclk) disable iff (!aresetn) s_axi_bvalid && wr_cause == 4'd8);
  WB_COV_R_STALL_LAST:     cover property (@(posedge aclk) disable iff (!aresetn) s_axi_rvalid && !s_axi_rready && rd_done);

endmodule : axi4_mem_slave_sva

`default_nettype wire
