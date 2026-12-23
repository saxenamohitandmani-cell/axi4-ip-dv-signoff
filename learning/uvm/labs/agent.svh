class apb_item extends uvm_sequence_item;
  `uvm_object_utils(apb_item)
  rand bit wr;
  rand bit [7:0] addr;
  rand bit [31:0] wdata;
  logic [31:0] rdata;
  logic err;
  int unsigned waits;
  constraint word_aligned {addr[1:0]==0;}
  function new(string name="apb_item"); super.new(name); endfunction
  function void do_copy(uvm_object rhs);
    apb_item s;
    if (!$cast(s, rhs)) `uvm_fatal("COPY","Expected apb_item")
    super.do_copy(rhs);
    wr=s.wr; addr=s.addr; wdata=s.wdata; rdata=s.rdata;
    err=s.err; waits=s.waits;
  endfunction
endclass

class agent_cfg extends uvm_object;
  `uvm_object_utils(agent_cfg)
  virtual apb_if vif;
  int fault;
  uvm_active_passive_enum mode=UVM_ACTIVE;
  function new(string name="agent_cfg"); super.new(name); endfunction
endclass

class apb_driver extends uvm_driver #(apb_item);
  `uvm_component_utils(apb_driver)
  agent_cfg cfg;
  function new(string name, uvm_component parent); super.new(name,parent); endfunction
  task run_phase(uvm_phase phase);
    apb_item tr;
    virtual apb_if p;
    p=cfg.vif;
    p.sel=0; p.enable=0; p.addr=0; p.wr=0; p.wdata=0;
    forever begin
      seq_item_port.get_next_item(tr);
      @(negedge p.clk);
      while (!p.rst_n) @(negedge p.clk);
      p.sel=1; p.enable=0; p.addr=tr.addr; p.wr=tr.wr; p.wdata=tr.wdata;
      @(negedge p.clk);
      p.enable=1;
      tr.waits=0;
      forever begin
        @(posedge p.clk);
        if (p.ready===1'b1) break;
        tr.waits++;
        if (tr.waits>8) `uvm_fatal("TIMEOUT","APB timeout")
        @(negedge p.clk);
        if (cfg.fault==2 && tr.wr) p.wdata=tr.wdata ^ 32'h1;
      end
      tr.rdata=p.rdata; tr.err=p.err;
      @(negedge p.clk);
      p.sel=0; p.enable=0;
      seq_item_port.item_done();
    end
  endtask
endclass

class apb_monitor extends uvm_monitor;
  `uvm_component_utils(apb_monitor)
  uvm_analysis_port #(apb_item) ap;
  agent_cfg cfg;
  function new(string name,uvm_component parent);
    super.new(name,parent); ap=new("ap",this);
  endfunction
  task run_phase(uvm_phase phase);
    virtual apb_if p;
    apb_item item;
    int nwait;
    bit pending;
    logic [7:0] base_addr;
    logic base_wr;
    logic [31:0] base_data;
    p=cfg.vif;
    forever begin
      @(posedge p.clk);
      if (!p.rst_n) begin pending=0; nwait=0; end
      else if (p.sel && !p.enable) begin
        if (pending) `uvm_error("PHASE","Setup repeated before completion")
        pending=1; nwait=0;
        base_addr=p.addr; base_wr=p.wr; base_data=p.wdata;
      end else if (p.sel && p.enable) begin
        if (!pending) `uvm_error("PHASE","Access without setup")
        if ({p.addr,p.wr} !== {base_addr,base_wr} || (base_wr && p.wdata!==base_data))
          `uvm_error("APB_HOLD",$sformatf("setup=%08h, access=%08h",base_data,p.wdata))
        if (p.ready!==1'b1) nwait++;
        else begin
          if (cfg.fault!=3 || item==null) item=apb_item::type_id::create("observed");
          item.addr=p.addr; item.wr=p.wr; item.wdata=p.wdata;
          item.rdata=p.rdata; item.err=p.err; item.waits=nwait;
          ap.write(item);
          pending=0;
        end
      end else if (pending) `uvm_error("PHASE","Transfer disappeared")
    end
  endtask
endclass

class apb_agent extends uvm_agent;
  `uvm_component_utils(apb_agent)
  uvm_sequencer #(apb_item) sqr;
  apb_driver drv;
  apb_monitor mon;
  agent_cfg cfg;
  function new(string name,uvm_component parent); super.new(name,parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(!uvm_config_db#(agent_cfg)::get(this,"","cfg",cfg))
      `uvm_fatal("CFG","Missing agent configuration")
    is_active=cfg.mode;
    mon=apb_monitor::type_id::create("mon",this); mon.cfg=cfg;
    if (get_is_active()==UVM_ACTIVE) begin
      sqr=uvm_sequencer#(apb_item)::type_id::create("sqr",this);
      drv=apb_driver::type_id::create("drv",this); drv.cfg=cfg;
    end
  endfunction
  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    if(get_is_active()==UVM_ACTIVE) drv.seq_item_port.connect(sqr.seq_item_export);
  endfunction
endclass
