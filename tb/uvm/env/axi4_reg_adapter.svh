// =============================================================================
// axi4_reg_adapter.svh - translate RAL operations <-> AXI4 bursts
// =============================================================================
class axi4_reg_adapter extends uvm_reg_adapter;
  `uvm_object_utils(axi4_reg_adapter)

  bit [AXI4_ID_W-1:0] ral_id = '1;   // distinctive ID for register traffic

  function new(string name = "axi4_reg_adapter");
    super.new(name);
    supports_byte_enable = 1;
    provides_responses   = 1;        // the driver calls put_response()
  endfunction

  virtual function uvm_sequence_item reg2bus(const ref uvm_reg_bus_op rw);
    axi4_seq_item it = axi4_seq_item::type_id::create("ral_item");
    it.dir        = (rw.kind == UVM_WRITE) ? AXI4_WRITE : AXI4_READ;
    it.id         = ral_id;
    it.addr       = rw.addr[31:0];
    it.len        = 0;
    it.size       = 3'd2;
    it.burst      = AXI4_INCR;
    it.addr_delay = 0;
    it.w_first    = 0;
    if (it.dir == AXI4_WRITE) begin
      it.data       = new[1];
      it.strb       = new[1];
      it.beat_delay = new[1];
      it.data[0]       = rw.data[31:0];
      it.strb[0]       = (rw.byte_en[3:0] == 4'h0) ? 4'hF : rw.byte_en[3:0];
      it.beat_delay[0] = 0;
    end else begin
      it.data       = new[0];
      it.strb       = new[0];
      it.beat_delay = new[0];
    end
    return it;
  endfunction

  virtual function void bus2reg(uvm_sequence_item bus_item, ref uvm_reg_bus_op rw);
    axi4_seq_item it;
    if (!$cast(it, bus_item)) begin
      `uvm_fatal("ADAPTER", "bus2reg: not an axi4_seq_item")
      return;
    end
    rw.kind    = it.is_write() ? UVM_WRITE : UVM_READ;
    rw.addr    = it.addr;
    rw.n_bits  = 32;
    rw.byte_en = it.is_write() && it.strb.size() > 0 ? it.strb[0] : 4'hF;
    if (it.is_write()) begin
      rw.data   = (it.data.size() > 0) ? it.data[0] : 0;
      rw.status = (it.bresp == AXI4_OKAY) ? UVM_IS_OK : UVM_NOT_OK;
    end else begin
      rw.data   = (it.rdata.size() > 0) ? it.rdata[0] : 0;
      rw.status = (it.rresp.size() > 0 && it.rresp[0] == AXI4_OKAY) ? UVM_IS_OK : UVM_NOT_OK;
    end
  endfunction

endclass : axi4_reg_adapter

// -----------------------------------------------------------------------------
// Only legal, OKAY, single-beat CSR accesses may update the register mirror.
// (Memory traffic and error bursts would otherwise confuse the predictor.)
// -----------------------------------------------------------------------------
class axi4_csr_filter extends uvm_subscriber #(axi4_seq_item);
  `uvm_component_utils(axi4_csr_filter)

  uvm_analysis_port #(axi4_seq_item) ap;
  axi4_env_cfg cfg;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void write(axi4_seq_item t);
    bit ok = t.is_write() ? (t.bresp == AXI4_OKAY) : (t.rresp.size() > 0 && t.rresp[0] == AXI4_OKAY);
    if (ok && axi4_in_csr(cfg, t.addr) && t.len == 0) ap.write(t);
  endfunction

endclass : axi4_csr_filter
