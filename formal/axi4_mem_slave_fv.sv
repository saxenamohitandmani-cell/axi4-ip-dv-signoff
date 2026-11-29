// =============================================================================
// axi4_mem_slave_fv.sv  -  formal verification harness (open-source Yosys)
//
// Open-source Yosys only understands *immediate* assertions (assert/assume/
// cover inside always blocks, with $past). So this harness re-expresses the
// key properties that way. With Tabby CAD / Jasper / Questa Formal you can
// prove the concurrent SVA files directly (see axi4_mem_slave_verific.sby).
//
// Two configurations (selected by `define from the .sby file):
//
//   default  : master is unconstrained except for AXI handshake rules.
//              Illegal bursts, CSR accesses, decode errors are all allowed.
//              Proves slave-side protocol: stability, BID/RID ordering,
//              RLAST position, B only after its data, no EXOKAY.
//
//   FV_DATA  : master restricted to legal memory bursts. Adds an end-to-end
//              DATA INTEGRITY check using a *symbolic word address*:
//              one arbitrary word (anyconst) is shadowed; whatever value is
//              written to it must be what is read back. Because the address
//              is arbitrary, a proof covers EVERY word at once.
//
// The harness reimplements AXI address arithmetic itself (fv_next_addr) so it
// is independent of the RTL package.
// =============================================================================
`default_nettype none

module axi4_mem_slave_fv #(
  parameter int ID_W        = 2,
  parameter int MEM_ADDR_W  = 5,      // 32 bytes = 8 words: small state space
  parameter int OUTSTANDING = 2,
  parameter int TBL         = 4       // >= OUTSTANDING + 2 (FIFO + engine)
) (
  input wire logic            aclk,
  input wire logic            aresetn,
  input wire logic [ID_W-1:0] awid,
  input wire logic [31:0]     awaddr,
  input wire logic [7:0]      awlen,
  input wire logic [2:0]      awsize,
  input wire logic [1:0]      awburst,
  input wire logic            awvalid,
  input wire logic [31:0]     wdata,
  input wire logic [3:0]      wstrb,
  input wire logic            wlast,
  input wire logic            wvalid,
  input wire logic            bready,
  input wire logic [ID_W-1:0] arid,
  input wire logic [31:0]     araddr,
  input wire logic [7:0]      arlen,
  input wire logic [2:0]      arsize,
  input wire logic [1:0]      arburst,
  input wire logic            arvalid,
  input wire logic            rready
);

  // ---------------------------------------------------------------------------
  // DUT
  // ---------------------------------------------------------------------------
  wire            awready, wready, bvalid, arready, rvalid, rlast;
  wire [ID_W-1:0] bid, rid;
  wire [1:0]      bresp, rresp;
  wire [31:0]     rdata;

  axi4_mem_slave #(.ID_W(ID_W), .MEM_ADDR_W(MEM_ADDR_W), .OUTSTANDING(OUTSTANDING)) dut (
    .aclk(aclk), .aresetn(aresetn),
    .s_axi_awid(awid), .s_axi_awaddr(awaddr), .s_axi_awlen(awlen), .s_axi_awsize(awsize),
    .s_axi_awburst(awburst), .s_axi_awlock(1'b0), .s_axi_awcache(4'h0), .s_axi_awprot(3'h0),
    .s_axi_awqos(4'h0), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
    .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wlast(wlast), .s_axi_wvalid(wvalid),
    .s_axi_wready(wready),
    .s_axi_bid(bid), .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
    .s_axi_arid(arid), .s_axi_araddr(araddr), .s_axi_arlen(arlen), .s_axi_arsize(arsize),
    .s_axi_arburst(arburst), .s_axi_arlock(1'b0), .s_axi_arcache(4'h0), .s_axi_arprot(3'h0),
    .s_axi_arqos(4'h0), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
    .s_axi_rid(rid), .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rlast(rlast),
    .s_axi_rvalid(rvalid), .s_axi_rready(rready)
  );

  wire aw_hs = awvalid && awready;
  wire w_hs  = wvalid  && wready;
  wire b_hs  = bvalid  && bready;
  wire ar_hs = arvalid && arready;
  wire r_hs  = rvalid  && rready;

  // ---------------------------------------------------------------------------
  // Independent AXI address arithmetic
  // ---------------------------------------------------------------------------
  function automatic [31:0] fv_next_addr(input [31:0] a, input [1:0] burst,
                                         input [2:0] size, input [7:0] len);
    reg [31:0] nb, wb;
    begin
      nb = 32'd1 << size;
      wb = ({24'd0, len} + 32'd1) << size;
      if (burst == 2'b00)      fv_next_addr = a;
      else if (burst == 2'b10) fv_next_addr = (a & ~(wb - 1)) | (((a & ~(nb - 1)) + nb) & (wb - 1));
      else                     fv_next_addr = (a & ~(nb - 1)) + nb;
    end
  endfunction

  function automatic [3:0] fv_lanes(input [31:0] a, input [2:0] size);
    reg [3:0] m;
    begin
      case (size)
        3'd0:    m = 4'b0001 << a[1:0];
        3'd1:    m = 4'b0011 << {a[1], 1'b0};
        default: m = 4'b1111;
      endcase
      fv_lanes = m & ~((4'b0001 << a[1:0]) - 4'b0001);
    end
  endfunction

  // ---------------------------------------------------------------------------
  // Reset: held low in the first cycle, high afterwards
  // ---------------------------------------------------------------------------
  reg init = 1'b1;
  always @(posedge aclk) init <= 1'b0;
  always @(*) begin
    if (init) assume (!aresetn);
    else      assume (aresetn);
  end
  reg past_ok = 1'b0;                       // $past() is meaningful
  always @(posedge aclk) past_ok <= !init;

  // ---------------------------------------------------------------------------
  // MASTER ASSUMPTIONS (what a legal AXI master guarantees)
  // ---------------------------------------------------------------------------
  always @(*) if (!aresetn) assume (!awvalid && !wvalid && !arvalid);

  // State-space reduction: addresses below 0x2_0000 still reach every region
  // (memory, DECERR hole, CSR window, DECERR above CSR) - see docs/04.
  always @(*) begin
    assume (awaddr[31:17] == '0);
    assume (araddr[31:17] == '0);
    assume (awlen <= 8'd15);
    assume (arlen <= 8'd15);
  end

  always @(posedge aclk) if (past_ok) begin
    if ($past(awvalid && !awready))
      assume (awvalid && awid == $past(awid) && awaddr == $past(awaddr) && awlen == $past(awlen) &&
              awsize == $past(awsize) && awburst == $past(awburst));
    if ($past(wvalid && !wready))
      assume (wvalid && wdata == $past(wdata) && wstrb == $past(wstrb) && wlast == $past(wlast));
    if ($past(arvalid && !arready))
      assume (arvalid && arid == $past(arid) && araddr == $past(araddr) && arlen == $past(arlen) &&
              arsize == $past(arsize) && arburst == $past(arburst));
  end

`ifdef FV_DATA
  // Legal, in-memory bursts only (no CSR access -> WR_PROTECT stays 0)
  always @(*) begin
    if (awvalid) begin
      assume (awaddr[31:MEM_ADDR_W] == '0);
      assume (awburst != 2'b11 && awsize <= 3'd2);
      if (awburst == 2'b10) assume ((awlen == 1 || awlen == 3 || awlen == 7) &&
                                    (awaddr & ((32'd1 << awsize) - 1)) == 0);
      assume (awlen <= 8'd7);
      // Keep INCR bursts inside the tiny formal memory. With the default
      // 4 KB memory the AXI 4 KB-boundary rule guarantees this; with a
      // 32-byte memory a burst could run off the end and alias to word 0
      // (found by BMC - see docs/04, "formal finding #2").
      if (awburst == 2'b01)
        assume (((awaddr & ~((32'd1 << awsize) - 1)) + (({24'd0, awlen} + 32'd1) << awsize))
                <= (32'd1 << MEM_ADDR_W));
    end
    if (arvalid) begin
      assume (araddr[31:MEM_ADDR_W] == '0);
      assume (arburst != 2'b11 && arsize <= 3'd2);
      if (arburst == 2'b10) assume ((arlen == 1 || arlen == 3 || arlen == 7) &&
                                    (araddr & ((32'd1 << arsize) - 1)) == 0);
      assume (arlen <= 8'd7);
      if (arburst == 2'b01)
        assume (((araddr & ~((32'd1 << arsize) - 1)) + (({24'd0, arlen} + 32'd1) << arsize))
                <= (32'd1 << MEM_ADDR_W));
    end
  end
`endif

  // ---------------------------------------------------------------------------
  // Model: in-order tables of accepted bursts
  // ---------------------------------------------------------------------------
  localparam int TW = $clog2(TBL);
  reg [ID_W-1:0] aw_id_t [TBL];  reg [7:0] aw_len_t [TBL];
  reg [31:0]     aw_adr_t[TBL];  reg [2:0] aw_sz_t  [TBL];  reg [1:0] aw_bt_t [TBL];
  reg [ID_W-1:0] ar_id_t [TBL];  reg [7:0] ar_len_t [TBL];
  reg [31:0]     ar_adr_t[TBL];  reg [2:0] ar_sz_t  [TBL];  reg [1:0] ar_bt_t [TBL];
  reg [7:0]      ar_epoch_t[TBL];

  reg [7:0] aw_cnt, wb_cnt, b_cnt, ar_cnt, rb_cnt;   // bursts: AW seen, W done, B, AR, R done
  reg [7:0] wbeat, rbeat;
  reg [31:0] w_addr, r_addr;                         // address of the current W / R beat

  wire [TW-1:0] wp = wb_cnt[TW-1:0];
  wire [TW-1:0] bp = b_cnt [TW-1:0];
  wire [TW-1:0] rp = rb_cnt[TW-1:0];

  wire w_known   = (wb_cnt != aw_cnt);
  wire [31:0] cur_w_addr = (wbeat == 0) ? aw_adr_t[wp] : w_addr;
  wire [31:0] cur_r_addr = (rbeat == 0) ? ar_adr_t[rp] : r_addr;

  // The DUT counts beats with AWLEN, so the model does the same
  wire w_last_beat = w_known && (wbeat == aw_len_t[wp]);

  // ---------------------------------------------------------------------------
  // Symbolic word + shadow (data integrity)
  // ---------------------------------------------------------------------------
  (* anyconst *) reg [MEM_ADDR_W-3:0] fv_word;
  reg [31:0] shadow, shadow_old;
  reg [3:0]  shadow_vld, shadow_old_vld;
  reg [7:0]  epoch;                                  // # writes to fv_word so far

  wire       w_hits   = w_hs && w_known && (cur_w_addr[31:MEM_ADDR_W] == '0) &&
                        (cur_w_addr[MEM_ADDR_W-1:2] == fv_word);
  wire [3:0] w_be     = wstrb & fv_lanes(cur_w_addr, aw_sz_t[wp]);
  wire       w_change = w_hits && (w_be != 4'd0);

  always @(posedge aclk) begin
    if (!aresetn) begin
      aw_cnt <= 0; wb_cnt <= 0; b_cnt <= 0; ar_cnt <= 0; rb_cnt <= 0;
      wbeat  <= 0; rbeat  <= 0; w_addr <= 0; r_addr <= 0;
      shadow_vld <= 0; shadow_old_vld <= 0; epoch <= 0;
      shadow <= 0; shadow_old <= 0;
    end else begin
      if (aw_hs) begin
        aw_id_t[aw_cnt[TW-1:0]] <= awid;   aw_len_t[aw_cnt[TW-1:0]] <= awlen;
        aw_adr_t[aw_cnt[TW-1:0]] <= awaddr; aw_sz_t[aw_cnt[TW-1:0]] <= awsize;
        aw_bt_t[aw_cnt[TW-1:0]] <= awburst;
        aw_cnt <= aw_cnt + 1;
      end
      if (w_hs && w_known) begin
        w_addr <= fv_next_addr(cur_w_addr, aw_bt_t[wp], aw_sz_t[wp], aw_len_t[wp]);
        if (w_last_beat) begin wbeat <= 0; wb_cnt <= wb_cnt + 1; end
        else               wbeat <= wbeat + 1;
      end
      if (w_change) begin
        shadow_old     <= shadow;
        shadow_old_vld <= shadow_vld;
        shadow         <= { w_be[3] ? wdata[31:24] : shadow[31:24],
                            w_be[2] ? wdata[23:16] : shadow[23:16],
                            w_be[1] ? wdata[15: 8] : shadow[15: 8],
                            w_be[0] ? wdata[ 7: 0] : shadow[ 7: 0] };
        shadow_vld     <= shadow_vld | w_be;
        epoch          <= epoch + 1;
      end
      if (b_hs) b_cnt <= b_cnt + 1;
      if (ar_hs) begin
        ar_id_t[ar_cnt[TW-1:0]] <= arid;   ar_len_t[ar_cnt[TW-1:0]] <= arlen;
        ar_adr_t[ar_cnt[TW-1:0]] <= araddr; ar_sz_t[ar_cnt[TW-1:0]] <= arsize;
        ar_bt_t[ar_cnt[TW-1:0]] <= arburst; ar_epoch_t[ar_cnt[TW-1:0]] <= epoch;
        ar_cnt <= ar_cnt + 1;
      end
      if (r_hs) begin
        r_addr <= fv_next_addr(cur_r_addr, ar_bt_t[rp], ar_sz_t[rp], ar_len_t[rp]);
        if (rlast) begin rbeat <= 0; rb_cnt <= rb_cnt + 1; end
        else         rbeat <= rbeat + 1;
      end
    end
  end

  // Keep the model tables from overflowing (bounded by DUT capacity anyway)
  always @(*) if (aresetn) begin
    assume ((aw_cnt - b_cnt)  <= TBL - 1);
    assume ((ar_cnt - rb_cnt) <= TBL - 1);
  end

  // ---------------------------------------------------------------------------
  // SLAVE ASSERTIONS
  // ---------------------------------------------------------------------------
  always @(posedge aclk) if (past_ok && $past(aresetn)) begin
    // stability of slave-driven channels
    if ($past(bvalid && !bready)) assert (bvalid && bid == $past(bid) && bresp == $past(bresp));
    if ($past(rvalid && !rready)) assert (rvalid && rid == $past(rid) && rresp == $past(rresp) &&
                                          rlast == $past(rlast) && rdata == $past(rdata));
  end

  always @(*) if (aresetn && !init) begin
    // B only after AW + all W beats, with the right ID
    if (bvalid) begin
      assert (b_cnt != aw_cnt);
      assert (b_cnt != wb_cnt);
      assert (bid == aw_id_t[bp]);
      assert (bresp != 2'b01);
    end
    // R only for an accepted AR, correct ID and RLAST position
    if (rvalid) begin
      assert (rb_cnt != ar_cnt);
      assert (rid == ar_id_t[rp]);
      assert (rlast == (rbeat == ar_len_t[rp]));
      assert (rresp != 2'b01);
      if (rresp != 2'b00) assert (rdata == 32'd0);
    end
    // the slave never accepts write data before it has the write address
    if (w_hs) assert (w_known);
  end

`ifdef FV_DATA
  // End-to-end data integrity for the symbolic word
  wire       r_hits = rvalid && (cur_r_addr[MEM_ADDR_W-1:2] == fv_word);
  wire [3:0] r_ln   = fv_lanes(cur_r_addr, ar_sz_t[rp]);
  wire [7:0] since  = epoch - ar_epoch_t[rp];        // writes to fv_word since AR

  function automatic match(input [31:0] d, input [31:0] ref_v, input [3:0] vld, input [3:0] ln);
    match = (!(vld[0] && ln[0]) || d[ 7: 0] == ref_v[ 7: 0]) &&
            (!(vld[1] && ln[1]) || d[15: 8] == ref_v[15: 8]) &&
            (!(vld[2] && ln[2]) || d[23:16] == ref_v[23:16]) &&
            (!(vld[3] && ln[3]) || d[31:24] == ref_v[31:24]);
  endfunction

  always @(*) if (aresetn && !init) begin
    if (bvalid) assert (bresp == 2'b00);
    if (rvalid) assert (rresp == 2'b00);
    if (r_hits && since == 0) assert (match(rdata, shadow, shadow_vld, r_ln));
    if (r_hits && since == 1) assert (match(rdata, shadow, shadow_vld, r_ln) ||
                                      match(rdata, shadow_old, shadow_old_vld, r_ln));
  end
`endif

  // ---------------------------------------------------------------------------
  // COVERS - reachability of interesting behaviour (run with 'mode cover')
  // ---------------------------------------------------------------------------
  always @(posedge aclk) if (aresetn && !init) begin
    cover (b_hs && bresp == 2'b00);                              // C0 OKAY write
    cover (r_hs && rlast && rresp == 2'b00 && ar_len_t[rp] == 3); // C1 4-beat read
    cover (awvalid && !awready && arvalid && !arready);           // C2 both FIFOs full
    cover (r_hs && rlast && ar_bt_t[rp] == 2'b10);               // C3 WRAP read done
    cover (w_hs && r_hs);                                        // C4 concurrent beats
`ifndef FV_DATA
    cover (b_hs && bresp == 2'b11);                              // C5 DECERR
    cover (r_hs && rresp == 2'b10);                              // C6 SLVERR
`else
    cover (r_hits && since == 0 && shadow_vld == 4'hF);          // C5 read-back of written word
`endif
  end

endmodule : axi4_mem_slave_fv

`default_nettype wire
