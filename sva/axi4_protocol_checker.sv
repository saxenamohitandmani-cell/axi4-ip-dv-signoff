// =============================================================================
// axi4_protocol_checker.sv
//
// Passive AXI4 protocol checker (concurrent SVA + small modelling layer).
// Attach it to the AXI signals between a master and an IN-ORDER slave.
// Every check has a rule ID (AXI_xxx) that appears in the error message, so
// a regression log can be grepped / triaged by rule.
//
// Groups
//   1. Handshake stability      (VALID must stay high, payload stable)
//   2. Reset behaviour
//   3. Master legality          (burst encoding, WRAP rules, 4 KB, size)
//      -> gated by 'chk_master_legal' so error-injection tests can turn
//         them off while still checking everything else
//   4. Write data / response ordering (WLAST, B after data, BID)
//   5. Read data ordering       (RLAST, RID, no R without AR)
//   6. Bounded liveness         (no channel stuck longer than MAX_WAIT)
//   7. X checks on control signals
//   8. Cover properties         (prove interesting scenarios happened)
//
// Tool notes
//   * Uses only |->, |=>, $stable, $past - supported by Questa, Xcelium, VCS,
//     Jasper, Tabby/Verific and Verilator 5.
//   * Liveness is implemented with counters (works in every simulator).
//   * The model tracks up to TBL_DEPTH outstanding bursts per direction.
// =============================================================================
`default_nettype none

module axi4_protocol_checker #(
  parameter int ID_W      = 4,
  parameter int MAX_WAIT  = 256,  // 0 disables liveness checks
  parameter int TBL_DEPTH = 16    // power of 2, >= outstanding bursts per direction
) (
  input wire logic            aclk,
  input wire logic            aresetn,
  // 0 = allow illegal master stimulus (error-response tests)
  input wire logic            chk_master_legal,
  // AW
  input wire logic [ID_W-1:0] awid,
  input wire logic [31:0]     awaddr,
  input wire logic [7:0]      awlen,
  input wire logic [2:0]      awsize,
  input wire logic [1:0]      awburst,
  input wire logic            awvalid,
  input wire logic            awready,
  // W
  input wire logic [31:0]     wdata,
  input wire logic [3:0]      wstrb,
  input wire logic            wlast,
  input wire logic            wvalid,
  input wire logic            wready,
  // B
  input wire logic [ID_W-1:0] bid,
  input wire logic [1:0]      bresp,
  input wire logic            bvalid,
  input wire logic            bready,
  // AR
  input wire logic [ID_W-1:0] arid,
  input wire logic [31:0]     araddr,
  input wire logic [7:0]      arlen,
  input wire logic [2:0]      arsize,
  input wire logic [1:0]      arburst,
  input wire logic            arvalid,
  input wire logic            arready,
  // R
  input wire logic [ID_W-1:0] rid,
  input wire logic [31:0]     rdata,
  input wire logic [1:0]      rresp,
  input wire logic            rlast,
  input wire logic            rvalid,
  input wire logic            rready
);

  localparam logic [1:0] FIXED = 2'b00, INCR = 2'b01, WRAP = 2'b10;
  localparam int TW = $clog2(TBL_DEPTH);

  wire aw_hs = awvalid && awready;
  wire w_hs  = wvalid  && wready;
  wire b_hs  = bvalid  && bready;
  wire ar_hs = arvalid && arready;
  wire r_hs  = rvalid  && rready;

  // ---------------------------------------------------------------------------
  // Helper functions
  // ---------------------------------------------------------------------------
  // Does an INCR burst cross a 4 KB boundary? (AXI A3.4.1)
  function automatic logic crosses_4k(logic [31:0] addr, logic [7:0] len, logic [2:0] size);
    logic [31:0] aligned;
    logic [31:0] last_byte;
    aligned   = addr & ~((32'd1 << size) - 32'd1);
    last_byte = aligned + (({24'd0, len} + 32'd1) << size) - 32'd1;
    return addr[31:12] != last_byte[31:12];
  endfunction

  function automatic logic wrap_len_ok(logic [7:0] len);
    return (len == 8'd1) || (len == 8'd3) || (len == 8'd7) || (len == 8'd15);
  endfunction

  // ===========================================================================
  // Modelling layer: in-order tables of outstanding bursts
  // ===========================================================================
  logic [ID_W-1:0] aw_id_tbl  [TBL_DEPTH];
  logic [7:0]      aw_len_tbl [TBL_DEPTH];
  logic [ID_W-1:0] ar_id_tbl  [TBL_DEPTH];
  logic [7:0]      ar_len_tbl [TBL_DEPTH];

  logic [31:0] aw_cnt, wburst_cnt, b_cnt;   // completed AW / W bursts / B
  logic [31:0] ar_cnt, rburst_cnt;          // completed AR / R bursts
  logic [7:0]  wbeat, rbeat;                // beat index inside current burst

  wire [TW-1:0] w_ptr = wburst_cnt[TW-1:0];
  wire [TW-1:0] b_ptr = b_cnt[TW-1:0];
  wire [TW-1:0] r_ptr = rburst_cnt[TW-1:0];

  wire w_addr_known = (wburst_cnt < aw_cnt);   // AW for the current W burst seen?

  always_ff @(posedge aclk) begin
    if (!aresetn) begin
      aw_cnt <= '0; wburst_cnt <= '0; b_cnt <= '0;
      ar_cnt <= '0; rburst_cnt <= '0;
      wbeat  <= '0; rbeat <= '0;
    end else begin
      if (aw_hs) begin
        aw_id_tbl [aw_cnt[TW-1:0]] <= awid;
        aw_len_tbl[aw_cnt[TW-1:0]] <= awlen;
        aw_cnt <= aw_cnt + 1;
      end
      if (w_hs) begin
        if (wlast) begin wbeat <= '0; wburst_cnt <= wburst_cnt + 1; end
        else             wbeat <= wbeat + 8'd1;
      end
      if (b_hs) b_cnt <= b_cnt + 1;
      if (ar_hs) begin
        ar_id_tbl [ar_cnt[TW-1:0]] <= arid;
        ar_len_tbl[ar_cnt[TW-1:0]] <= arlen;
        ar_cnt <= ar_cnt + 1;
      end
      if (r_hs) begin
        if (rlast) begin rbeat <= '0; rburst_cnt <= rburst_cnt + 1; end
        else             rbeat <= rbeat + 8'd1;
      end
    end
  end

  // ===========================================================================
  // 1. Handshake stability (AXI A3.2.1: once VALID is asserted it must remain
  //    asserted until the handshake, and the payload must not change)
  // ===========================================================================
  AXI_AW_STABLE: assert property (@(posedge aclk) disable iff (!aresetn)
    awvalid && !awready |=> awvalid && $stable({awid, awaddr, awlen, awsize, awburst}))
    else $error("AXI_AW_STABLE: AWVALID dropped or AW payload changed before AWREADY");

  AXI_W_STABLE: assert property (@(posedge aclk) disable iff (!aresetn)
    wvalid && !wready |=> wvalid && $stable({wdata, wstrb, wlast}))
    else $error("AXI_W_STABLE: WVALID dropped or W payload changed before WREADY");

  AXI_B_STABLE: assert property (@(posedge aclk) disable iff (!aresetn)
    bvalid && !bready |=> bvalid && $stable({bid, bresp}))
    else $error("AXI_B_STABLE: BVALID dropped or B payload changed before BREADY");

  AXI_AR_STABLE: assert property (@(posedge aclk) disable iff (!aresetn)
    arvalid && !arready |=> arvalid && $stable({arid, araddr, arlen, arsize, arburst}))
    else $error("AXI_AR_STABLE: ARVALID dropped or AR payload changed before ARREADY");

  AXI_R_STABLE: assert property (@(posedge aclk) disable iff (!aresetn)
    rvalid && !rready |=> rvalid && $stable({rid, rdata, rresp, rlast}))
    else $error("AXI_R_STABLE: RVALID dropped or R payload changed before RREADY");

  // ===========================================================================
  // 2. Reset (AXI A3.1.2: slave VALID outputs low while ARESETn is low)
  // ===========================================================================
  AXI_RST_SLAVE_VALID: assert property (@(posedge aclk)
    !aresetn |=> !bvalid && !rvalid)
    else $error("AXI_RST_SLAVE_VALID: BVALID/RVALID not low after reset");

  AXI_RST_MASTER_VALID: assert property (@(posedge aclk)
    !aresetn |-> !awvalid && !wvalid && !arvalid)
    else $error("AXI_RST_MASTER_VALID: master VALID high during reset");

  // ===========================================================================
  // 3. Master legality (gated)
  // ===========================================================================
  AXI_AW_BURST_RSVD: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    awvalid |-> awburst != 2'b11)
    else $error("AXI_AW_BURST_RSVD: AWBURST=2'b11 is reserved");

  AXI_AR_BURST_RSVD: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    arvalid |-> arburst != 2'b11)
    else $error("AXI_AR_BURST_RSVD: ARBURST=2'b11 is reserved");

  AXI_AW_SIZE: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    awvalid |-> awsize <= 3'd2)
    else $error("AXI_AW_SIZE: AWSIZE wider than the 32-bit data bus");

  AXI_AR_SIZE: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    arvalid |-> arsize <= 3'd2)
    else $error("AXI_AR_SIZE: ARSIZE wider than the 32-bit data bus");

  AXI_AW_WRAP_LEN: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    awvalid && awburst == WRAP |-> wrap_len_ok(awlen))
    else $error("AXI_AW_WRAP_LEN: WRAP burst length must be 2, 4, 8 or 16");

  AXI_AR_WRAP_LEN: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    arvalid && arburst == WRAP |-> wrap_len_ok(arlen))
    else $error("AXI_AR_WRAP_LEN: WRAP burst length must be 2, 4, 8 or 16");

  AXI_AW_WRAP_ALIGN: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    awvalid && awburst == WRAP |-> (awaddr & ((32'd1 << awsize) - 32'd1)) == 32'd0)
    else $error("AXI_AW_WRAP_ALIGN: WRAP start address must be size-aligned");

  AXI_AR_WRAP_ALIGN: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    arvalid && arburst == WRAP |-> (araddr & ((32'd1 << arsize) - 32'd1)) == 32'd0)
    else $error("AXI_AR_WRAP_ALIGN: WRAP start address must be size-aligned");

  AXI_AW_4K: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    awvalid && awburst == INCR |-> !crosses_4k(awaddr, awlen, awsize))
    else $error("AXI_AW_4K: INCR write burst crosses a 4 KB boundary");

  AXI_AR_4K: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    arvalid && arburst == INCR |-> !crosses_4k(araddr, arlen, arsize))
    else $error("AXI_AR_4K: INCR read burst crosses a 4 KB boundary");

  AXI_AW_FIXED_LEN: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    awvalid && awburst == FIXED |-> awlen <= 8'd15)
    else $error("AXI_AW_FIXED_LEN: FIXED burst longer than 16 beats");

  AXI_AR_FIXED_LEN: assert property (@(posedge aclk) disable iff (!aresetn || !chk_master_legal)
    arvalid && arburst == FIXED |-> arlen <= 8'd15)
    else $error("AXI_AR_FIXED_LEN: FIXED burst longer than 16 beats");

  // ===========================================================================
  // 4. Write data and response ordering
  // ===========================================================================
  // WLAST must be on beat AWLEN (only checkable once the AW has been seen)
  AXI_W_LAST: assert property (@(posedge aclk) disable iff (!aresetn)
    w_hs && w_addr_known |-> wlast == (wbeat == aw_len_tbl[w_ptr]))
    else $error("AXI_W_LAST: WLAST does not match AWLEN");

  // A write response needs a completed AW *and* a completed W burst (A3.3.1)
  AXI_B_AFTER_W: assert property (@(posedge aclk) disable iff (!aresetn)
    bvalid |-> (b_cnt < aw_cnt) && (b_cnt < wburst_cnt))
    else $error("AXI_B_AFTER_W: BVALID without a completed AW + W burst");

  // In-order slave: BID equals the ID of the oldest unanswered AW
  AXI_B_ID: assert property (@(posedge aclk) disable iff (!aresetn)
    bvalid && (b_cnt < aw_cnt) |-> bid == aw_id_tbl[b_ptr])
    else $error("AXI_B_ID: BID does not match the oldest outstanding AWID");

  AXI_B_NO_EXOKAY: assert property (@(posedge aclk) disable iff (!aresetn)
    bvalid |-> bresp != 2'b01)
    else $error("AXI_B_NO_EXOKAY: EXOKAY returned but exclusive access is not supported");

  // ===========================================================================
  // 5. Read data ordering
  // ===========================================================================
  AXI_R_AFTER_AR: assert property (@(posedge aclk) disable iff (!aresetn)
    rvalid |-> rburst_cnt < ar_cnt)
    else $error("AXI_R_AFTER_AR: RVALID without an outstanding AR");

  AXI_R_ID: assert property (@(posedge aclk) disable iff (!aresetn)
    rvalid && (rburst_cnt < ar_cnt) |-> rid == ar_id_tbl[r_ptr])
    else $error("AXI_R_ID: RID does not match the oldest outstanding ARID");

  AXI_R_LAST: assert property (@(posedge aclk) disable iff (!aresetn)
    rvalid && (rburst_cnt < ar_cnt) |-> rlast == (rbeat == ar_len_tbl[r_ptr]))
    else $error("AXI_R_LAST: RLAST does not match ARLEN");

  AXI_R_NO_EXOKAY: assert property (@(posedge aclk) disable iff (!aresetn)
    rvalid |-> rresp != 2'b01)
    else $error("AXI_R_NO_EXOKAY: EXOKAY returned but exclusive access is not supported");

  // ===========================================================================
  // 6. Bounded liveness (counter based - portable to every simulator)
  // ===========================================================================
  generate if (MAX_WAIT > 0) begin : g_live
    int unsigned aw_wait, w_wait, ar_wait, b_wait, r_wait;
    always_ff @(posedge aclk) begin
      if (!aresetn) begin
        aw_wait <= 0; w_wait <= 0; ar_wait <= 0; b_wait <= 0; r_wait <= 0;
      end else begin
        aw_wait <= (awvalid && !awready) ? aw_wait + 1 : 0;
        w_wait  <= (wvalid  && !wready ) ? w_wait  + 1 : 0;
        ar_wait <= (arvalid && !arready) ? ar_wait + 1 : 0;
        // response owed by the slave but not presented
        b_wait  <= ((b_cnt < aw_cnt) && (b_cnt < wburst_cnt) && !bvalid) ? b_wait + 1 : 0;
        r_wait  <= ((rburst_cnt < ar_cnt) && !rvalid) ? r_wait + 1 : 0;
      end
    end
    AXI_LIVE_AWREADY: assert property (@(posedge aclk) disable iff (!aresetn) aw_wait < MAX_WAIT)
      else $error("AXI_LIVE_AWREADY: AWVALID waited > %0d cycles", MAX_WAIT);
    AXI_LIVE_WREADY:  assert property (@(posedge aclk) disable iff (!aresetn) w_wait  < MAX_WAIT)
      else $error("AXI_LIVE_WREADY: WVALID waited > %0d cycles", MAX_WAIT);
    AXI_LIVE_ARREADY: assert property (@(posedge aclk) disable iff (!aresetn) ar_wait < MAX_WAIT)
      else $error("AXI_LIVE_ARREADY: ARVALID waited > %0d cycles", MAX_WAIT);
    AXI_LIVE_BVALID:  assert property (@(posedge aclk) disable iff (!aresetn) b_wait  < MAX_WAIT)
      else $error("AXI_LIVE_BVALID: write response owed for > %0d cycles", MAX_WAIT);
    AXI_LIVE_RVALID:  assert property (@(posedge aclk) disable iff (!aresetn) r_wait  < MAX_WAIT)
      else $error("AXI_LIVE_RVALID: read data owed for > %0d cycles", MAX_WAIT);
  end endgenerate

  // ===========================================================================
  // 7. X checks (control signals must never be X/Z out of reset)
  // ===========================================================================
  AXI_X_VALIDS: assert property (@(posedge aclk) disable iff (!aresetn)
    !$isunknown({awvalid, wvalid, bvalid, arvalid, rvalid, awready, wready, bready, arready, rready}))
    else $error("AXI_X_VALIDS: X/Z on a VALID or READY signal");

  AXI_X_B: assert property (@(posedge aclk) disable iff (!aresetn)
    bvalid |-> !$isunknown({bid, bresp}))
    else $error("AXI_X_B: X/Z on BID/BRESP while BVALID");

  AXI_X_R: assert property (@(posedge aclk) disable iff (!aresetn)
    rvalid |-> !$isunknown({rid, rresp, rlast}))
    else $error("AXI_X_R: X/Z on RID/RRESP/RLAST while RVALID");

  // ===========================================================================
  // 8. Covers - "did the interesting things actually happen?"
  // ===========================================================================
  COV_AW_BACKPRESSURE: cover property (@(posedge aclk) disable iff (!aresetn) awvalid && !awready);
  COV_AR_BACKPRESSURE: cover property (@(posedge aclk) disable iff (!aresetn) arvalid && !arready);
  COV_B_STALL:         cover property (@(posedge aclk) disable iff (!aresetn) bvalid && !bready);
  COV_R_STALL:         cover property (@(posedge aclk) disable iff (!aresetn) rvalid && !rready);
  COV_W_BEFORE_AW:     cover property (@(posedge aclk) disable iff (!aresetn) wvalid && !w_addr_known);
  COV_RW_SAME_CYCLE:   cover property (@(posedge aclk) disable iff (!aresetn) w_hs && r_hs);
  COV_WR_OUTSTANDING:  cover property (@(posedge aclk) disable iff (!aresetn) aw_hs && (aw_cnt - b_cnt) >= 3);
  COV_RD_OUTSTANDING:  cover property (@(posedge aclk) disable iff (!aresetn) ar_hs && (ar_cnt - rburst_cnt) >= 3);
  COV_MAX_LEN_READ:    cover property (@(posedge aclk) disable iff (!aresetn) r_hs && rlast && rbeat == 8'd255);
  COV_SLVERR:          cover property (@(posedge aclk) disable iff (!aresetn) b_hs && bresp == 2'b10);
  COV_DECERR:          cover property (@(posedge aclk) disable iff (!aresetn) r_hs && rresp == 2'b11);

  // wdata / rdata / wstrb are payload only (stability is checked above)
  wire unused_ok = &{1'b0, wdata, wstrb, rdata};

endmodule : axi4_protocol_checker

`default_nettype wire
