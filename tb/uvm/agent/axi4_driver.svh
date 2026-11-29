// =============================================================================
// axi4_driver.svh - pipelined AXI4 MASTER driver
//
// Architecture (one thread per AXI channel - the channels are independent):
//
//   seq_item_port.get() --> get_loop --+--> aw_mb --> aw_loop  (AW)
//                                      +--> w_mb  --> w_loop   (W)
//                                      +--> ar_mb --> ar_loop  (AR)
//                          b_loop  (BREADY + collect B, by BID)
//                          r_loop  (RREADY + collect R, by RID)
//
// * get() (not get_next_item) so many bursts can be in flight at once.
// * Responses go back with put_response(); sequences receive them through
//   the response handler in axi4_base_seq.
// * Every loop stays aligned to drv_cb: it only blocks on @(vif.drv_cb),
//   never on a mailbox, so a drive always happens right after a clock edge.
// =============================================================================
class axi4_driver extends uvm_driver #(axi4_seq_item);
  `uvm_component_utils(axi4_driver)

  virtual axi4_if  vif;
  axi4_agent_cfg   cfg;

  mailbox #(axi4_seq_item) aw_mb = new();
  mailbox #(axi4_seq_item) w_mb  = new();
  mailbox #(axi4_seq_item) ar_mb = new();
  axi4_seq_item            wr_pend[$];      // waiting for B (issue order)
  axi4_seq_item            rd_pend[$];      // waiting for R (issue order)
  semaphore                wr_slots, rd_slots;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (cfg == null && !uvm_config_db#(axi4_agent_cfg)::get(this, "", "cfg", cfg))
      `uvm_fatal("NOCFG", "axi4_agent_cfg not set")
    vif      = cfg.vif;
    wr_slots = new(cfg.max_wr_outstanding);
    rd_slots = new(cfg.max_rd_outstanding);
  endfunction

  task run_phase(uvm_phase phase);
    vif.master_idle();
    wait (vif.aresetn === 1'b1);
    @(vif.drv_cb);
    fork
      get_loop();
      aw_loop();
      w_loop();
      b_loop();
      ar_loop();
      r_loop();
    join
  endtask

  // ---------------------------------------------------------------------------
  task get_loop();
    forever begin
      axi4_seq_item it;
      seq_item_port.get(it);
      `uvm_info("DRV", {"got ", it.convert2string()}, UVM_HIGH)
      it.drv_aw_sent = 1'b0;
      if (it.dir == AXI4_WRITE) begin
        wr_slots.get(1);
        wr_pend.push_back(it);
        void'(aw_mb.try_put(it));
        void'(w_mb.try_put(it));
      end else begin
        rd_slots.get(1);
        rd_pend.push_back(it);
        void'(ar_mb.try_put(it));
      end
    end
  endtask

  // ---------------------------------------------------------------------------
  task aw_loop();
    axi4_seq_item it;
    forever begin
      if (!aw_mb.try_get(it)) begin
        @(vif.drv_cb);
        continue;
      end
      repeat (it.addr_delay) @(vif.drv_cb);
      vif.drv_cb.awid    <= it.id;
      vif.drv_cb.awaddr  <= it.addr;
      vif.drv_cb.awlen   <= it.len;
      vif.drv_cb.awsize  <= it.size;
      vif.drv_cb.awburst <= it.burst;
      vif.drv_cb.awlock  <= it.lock;
      vif.drv_cb.awcache <= it.cache;
      vif.drv_cb.awprot  <= it.prot;
      vif.drv_cb.awqos   <= it.qos;
      vif.drv_cb.awvalid <= 1'b1;
      @(vif.drv_cb);
      while (vif.drv_cb.awready !== 1'b1) @(vif.drv_cb);
      vif.drv_cb.awvalid <= 1'b0;
      it.drv_aw_sent = 1'b1;
    end
  endtask

  // ---------------------------------------------------------------------------
  task w_loop();
    axi4_seq_item it;
    forever begin
      if (!w_mb.try_get(it)) begin
        @(vif.drv_cb);
        continue;
      end
      // W may precede AW only if both the agent and the item allow it
      while (!(cfg.allow_w_before_aw && it.w_first) && !it.drv_aw_sent) @(vif.drv_cb);
      foreach (it.data[i]) begin
        repeat (it.beat_delay[i]) @(vif.drv_cb);
        vif.drv_cb.wdata  <= it.data[i];
        vif.drv_cb.wstrb  <= it.strb[i];
        vif.drv_cb.wlast  <= (i == it.data.size() - 1);
        vif.drv_cb.wvalid <= 1'b1;
        @(vif.drv_cb);
        while (vif.drv_cb.wready !== 1'b1) @(vif.drv_cb);
        vif.drv_cb.wvalid <= 1'b0;
        vif.drv_cb.wlast  <= 1'b0;
      end
    end
  endtask

  // ---------------------------------------------------------------------------
  task ar_loop();
    axi4_seq_item it;
    forever begin
      if (!ar_mb.try_get(it)) begin
        @(vif.drv_cb);
        continue;
      end
      repeat (it.addr_delay) @(vif.drv_cb);
      vif.drv_cb.arid    <= it.id;
      vif.drv_cb.araddr  <= it.addr;
      vif.drv_cb.arlen   <= it.len;
      vif.drv_cb.arsize  <= it.size;
      vif.drv_cb.arburst <= it.burst;
      vif.drv_cb.arlock  <= it.lock;
      vif.drv_cb.arcache <= it.cache;
      vif.drv_cb.arprot  <= it.prot;
      vif.drv_cb.arqos   <= it.qos;
      vif.drv_cb.arvalid <= 1'b1;
      @(vif.drv_cb);
      while (vif.drv_cb.arready !== 1'b1) @(vif.drv_cb);
      vif.drv_cb.arvalid <= 1'b0;
    end
  endtask

  // ---------------------------------------------------------------------------
  // B channel: 'rdy' is the BREADY value the DUT saw at this edge
  // ---------------------------------------------------------------------------
  task b_loop();
    bit rdy = 1'b0;
    forever begin
      @(vif.drv_cb);
      if (rdy && vif.drv_cb.bvalid === 1'b1) complete_write(vif.drv_cb.bid, axi4_resp_e'(vif.drv_cb.bresp));
      rdy = ($urandom_range(99) >= cfg.bready_stall_pct);
      vif.drv_cb.bready <= rdy;
    end
  endtask

  function void complete_write(bit [AXI4_ID_W-1:0] bid, axi4_resp_e bresp);
    foreach (wr_pend[i]) begin
      if (wr_pend[i].id == bid) begin
        axi4_seq_item it = wr_pend[i];
        wr_pend.delete(i);
        it.bresp = bresp;
        wr_slots.put(1);
        seq_item_port.put_response(it);
        return;
      end
    end
    `uvm_error("DRV_B", $sformatf("B response with BID=%0h but no outstanding write with that ID", bid))
  endfunction

  // ---------------------------------------------------------------------------
  // R channel
  // ---------------------------------------------------------------------------
  task r_loop();
    bit rdy = 1'b0;
    forever begin
      @(vif.drv_cb);
      if (rdy && vif.drv_cb.rvalid === 1'b1)
        collect_read(vif.drv_cb.rid, vif.drv_cb.rdata, axi4_resp_e'(vif.drv_cb.rresp), vif.drv_cb.rlast);
      rdy = ($urandom_range(99) >= cfg.rready_stall_pct);
      vif.drv_cb.rready <= rdy;
    end
  endtask

  function void collect_read(bit [AXI4_ID_W-1:0] rid, bit [31:0] rdata, axi4_resp_e rresp, bit rlast);
    foreach (rd_pend[i]) begin
      if (rd_pend[i].id == rid) begin
        axi4_seq_item it = rd_pend[i];
        it.rdata.push_back(rdata);
        it.rresp.push_back(rresp);
        if (rlast) begin
          rd_pend.delete(i);
          rd_slots.put(1);
          seq_item_port.put_response(it);
        end
        return;
      end
    end
    `uvm_error("DRV_R", $sformatf("R beat with RID=%0h but no outstanding read with that ID", rid))
  endfunction

endclass : axi4_driver
