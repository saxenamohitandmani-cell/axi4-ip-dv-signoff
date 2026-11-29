// =============================================================================
// axi4_monitor.svh - passive AXI4 monitor
//
// Re-assembles complete bursts from the five channels purely by observing
// handshakes (it never looks at the driver). Generic AXI4 rules are used:
//   * W beats belong to the oldest AW whose data is incomplete
//     (W beats arriving before their AW are buffered)
//   * B matches the oldest complete write with the same ID
//   * R beats match the oldest outstanding read with the same ID
//     (so interleaved read data from a reordering slave would also work)
//
// Ports
//   ap_start : burst accepted on AW/AR (scoreboard uses this to know what
//              is in flight)
//   ap       : burst completed (B received / last R beat)
// =============================================================================
class axi4_monitor extends uvm_monitor;
  `uvm_component_utils(axi4_monitor)

  virtual axi4_if vif;
  axi4_agent_cfg  cfg;

  uvm_analysis_port #(axi4_seq_item) ap;
  uvm_analysis_port #(axi4_seq_item) ap_start;

  longint unsigned cyc;
  axi4_seq_item    wr_need_data[$];
  axi4_seq_item    wr_need_resp[$];
  axi4_seq_item    rd_need_resp[$];
  bit [31:0]       early_data[$];
  bit [3:0]        early_strb[$];
  longint unsigned early_cyc[$];
  int unsigned     aw_wait, ar_wait, b_wait;
  int unsigned     n_wr, n_rd;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap       = new("ap", this);
    ap_start = new("ap_start", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (cfg == null && !uvm_config_db#(axi4_agent_cfg)::get(this, "", "cfg", cfg))
      `uvm_fatal("NOCFG", "axi4_agent_cfg not set")
    vif = cfg.vif;
  endfunction

  task run_phase(uvm_phase phase);
    forever begin
      @(vif.mon_cb);
      cyc++;
      if (vif.mon_cb.aresetn !== 1'b1) begin
        flush();
        continue;
      end
      sample_aw();
      sample_w();
      sample_b();
      sample_ar();
      sample_r();
    end
  endtask

  function void flush();
    wr_need_data.delete(); wr_need_resp.delete(); rd_need_resp.delete();
    early_data.delete(); early_strb.delete(); early_cyc.delete();
    aw_wait = 0; ar_wait = 0; b_wait = 0;
  endfunction

  // ---------------------------------------------------------------------------
  function void sample_aw();
    axi4_seq_item it;
    if (vif.mon_cb.awvalid !== 1'b1) return;
    if (vif.mon_cb.awready !== 1'b1) begin aw_wait++; return; end
    it = axi4_seq_item::type_id::create("mon_wr");
    it.dir         = AXI4_WRITE;
    it.id          = vif.mon_cb.awid;
    it.addr        = vif.mon_cb.awaddr;
    it.len         = vif.mon_cb.awlen;
    it.size        = vif.mon_cb.awsize;
    it.burst       = axi4_burst_e'(vif.mon_cb.awburst);
    it.data        = new[0];
    it.strb        = new[0];
    it.cyc_addr    = cyc;
    it.addr_wait   = aw_wait;
    it.outstanding = wr_need_resp.size();
    it.overlapped  = (rd_need_resp.size() > 0);
    aw_wait = 0;
    // attach W beats that arrived before this AW
    while (early_data.size() > 0 && !it.wdata_complete()) begin
      it.push_wbeat(early_data.pop_front(), early_strb.pop_front(), early_cyc.pop_front());
      it.w_before_aw = 1'b1;
    end
    if (!it.wdata_complete()) wr_need_data.push_back(it);
    wr_need_resp.push_back(it);
    ap_start.write(it);
  endfunction

  function void sample_w();
    if (!(vif.mon_cb.wvalid === 1'b1 && vif.mon_cb.wready === 1'b1)) return;
    if (wr_need_data.size() > 0) begin
      wr_need_data[0].push_wbeat(vif.mon_cb.wdata, vif.mon_cb.wstrb, cyc);
      if (wr_need_data[0].wdata_complete()) void'(wr_need_data.pop_front());
    end else begin
      early_data.push_back(vif.mon_cb.wdata);
      early_strb.push_back(vif.mon_cb.wstrb);
      early_cyc.push_back(cyc);
    end
  endfunction

  function void sample_b();
    if (vif.mon_cb.bvalid !== 1'b1) return;
    if (vif.mon_cb.bready !== 1'b1) begin b_wait++; return; end
    foreach (wr_need_resp[i]) begin
      if (wr_need_resp[i].id == vif.mon_cb.bid && wr_need_resp[i].wdata_complete()) begin
        axi4_seq_item it = wr_need_resp[i];
        wr_need_resp.delete(i);
        it.bresp      = axi4_resp_e'(vif.mon_cb.bresp);
        it.cyc_resp   = cyc;
        it.resp_stall = b_wait;
        b_wait = 0;
        n_wr++;
        `uvm_info("MON", {"done ", it.convert2string()}, UVM_HIGH)
        ap.write(it);
        return;
      end
    end
    `uvm_error("MON_B", $sformatf("B handshake BID=%0h matches no complete outstanding write", vif.mon_cb.bid))
  endfunction

  function void sample_ar();
    axi4_seq_item it;
    if (vif.mon_cb.arvalid !== 1'b1) return;
    if (vif.mon_cb.arready !== 1'b1) begin ar_wait++; return; end
    it = axi4_seq_item::type_id::create("mon_rd");
    it.dir         = AXI4_READ;
    it.id          = vif.mon_cb.arid;
    it.addr        = vif.mon_cb.araddr;
    it.len         = vif.mon_cb.arlen;
    it.size        = vif.mon_cb.arsize;
    it.burst       = axi4_burst_e'(vif.mon_cb.arburst);
    it.cyc_addr    = cyc;
    it.addr_wait   = ar_wait;
    it.outstanding = rd_need_resp.size();
    it.overlapped  = (wr_need_resp.size() > 0);
    ar_wait = 0;
    rd_need_resp.push_back(it);
    ap_start.write(it);
  endfunction

  function void sample_r();
    if (vif.mon_cb.rvalid !== 1'b1) return;
    foreach (rd_need_resp[i]) begin
      if (rd_need_resp[i].id == vif.mon_cb.rid) begin
        axi4_seq_item it = rd_need_resp[i];
        if (vif.mon_cb.rready !== 1'b1) begin it.resp_stall++; return; end
        it.rdata.push_back(vif.mon_cb.rdata);
        it.rresp.push_back(axi4_resp_e'(vif.mon_cb.rresp));
        it.cyc_beat.push_back(cyc);
        if (wr_need_resp.size() > 0) it.overlapped = 1'b1;
        if (vif.mon_cb.rlast === 1'b1) begin
          rd_need_resp.delete(i);
          it.cyc_resp = cyc;
          n_rd++;
          if (it.rdata.size() != it.num_beats())
            `uvm_error("MON_R", $sformatf("RLAST after %0d beats, ARLEN+1=%0d : %s",
                                         it.rdata.size(), it.num_beats(), it.convert2string()))
          `uvm_info("MON", {"done ", it.convert2string()}, UVM_HIGH)
          ap.write(it);
        end
        return;
      end
    end
    if (vif.mon_cb.rready === 1'b1)
      `uvm_error("MON_R", $sformatf("R handshake RID=%0h matches no outstanding read", vif.mon_cb.rid))
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("MON", $sformatf("observed %0d write bursts, %0d read bursts", n_wr, n_rd), UVM_LOW)
  endfunction

endclass : axi4_monitor
