// No stimulus handles enter this model. The monitor publishes one item per completion.
class apb_checker extends uvm_scoreboard;
  `uvm_component_utils(apb_checker)
  uvm_analysis_imp #(apb_item,apb_checker) bus;
  bit [7:0] ctrl=0, flags=8'h0F, fifo[$];
  apb_item history[$];
  int writes, reads, rejected;
  function new(string name,uvm_component parent);
    super.new(name,parent); bus=new("bus",this);
  endfunction
  function void write(apb_item t);
    logic [31:0] expected;
    bit bad;
    expected=0; bad=0;
    history.push_back(t);  // Contract: a fresh immutable object for each transfer.
    if (t.wr) writes++; else reads++;
    if (t.waits!=1) `uvm_error("WAIT","Expected exactly one wait cycle")
    case(t.addr)
      0: if (t.wr) ctrl=t.wdata[7:0]; else expected[7:0]=ctrl;
      4: if (t.wr) begin
           if (fifo.size()==2) bad=1;
           else fifo.push_back(t.wdata[7:0]);
         end else begin
           if (!fifo.size()) bad=1;
           else expected[7:0]=fifo.pop_front();
         end
      8: if (t.wr) bad=1; else expected=fifo.size();
      12: if (t.wr) flags &= ~t.wdata[7:0]; else expected[7:0]=flags;
      default: bad=1;
    endcase
    if (t.err) rejected++;
    if (t.err!==bad) `uvm_error("BUS_ERR","Unexpected error response")
    if (!bad && !t.wr && expected!==t.rdata)
      `uvm_error("READBACK",$sformatf("addr=%02h expected=%08h got=%08h",t.addr,expected,t.rdata))
    `uvm_info("OBS",$sformatf("idx=%0d wr=%b a=%02h w=%08h r=%08h err=%b wait=%0d",history.size(),t.wr,t.addr,t.wdata,t.rdata,t.err,t.waits),UVM_LOW)
  endfunction
  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if(fifo.size()!=0) `uvm_error("LEFTOVER","Reference FIFO still has data")
    if(!history.size()) `uvm_error("EMPTY","No observations")
    `uvm_info("TRAFFIC",$sformatf("writes=%0d reads=%0d rejected=%0d",writes,reads,rejected),UVM_LOW)
  endfunction
endclass

class ctrl_reg extends uvm_reg;
  `uvm_object_utils(ctrl_reg)
  uvm_reg_field value;
  function new(string name="ctrl_reg"); super.new(name,32,UVM_NO_COVERAGE); endfunction
  function void build();
    value=uvm_reg_field::type_id::create("value");
    value.configure(this,8,0,"RW",0,'h0,1,0,0);
  endfunction
endclass

class ctrl_block extends uvm_reg_block;
  `uvm_object_utils(ctrl_block)
  ctrl_reg ctrl;
  function new(string name="ctrl_block");super.new(name,UVM_NO_COVERAGE);endfunction
  function void build();
    default_map=create_map("default_map",0,4,UVM_LITTLE_ENDIAN,1);
    ctrl=ctrl_reg::type_id::create("ctrl");
    ctrl.configure(this,null,"");
    ctrl.build();
    default_map.add_reg(ctrl,0,"RW");
    lock_model();
  endfunction
endclass

class ctrl_adapter extends uvm_reg_adapter;
  `uvm_object_utils(ctrl_adapter)
  function new(string name="ctrl_adapter");
    super.new(name); provides_responses=0; supports_byte_enable=0;
  endfunction
  virtual function uvm_sequence_item reg2bus(const ref uvm_reg_bus_op rw);
    apb_item t;
    t=apb_item::type_id::create("reg_bus");
    t.addr=rw.addr[7:0]; t.wr=(rw.kind==UVM_WRITE); t.wdata=rw.data[31:0];
    return t;
  endfunction
  virtual function void bus2reg(uvm_sequence_item bus_item,ref uvm_reg_bus_op rw);
    apb_item t;
    if (!$cast(t,bus_item)) `uvm_fatal("ADAPT","Wrong bus item")
    rw.addr=uvm_reg_addr_t'(t.addr); rw.kind=t.wr ? UVM_WRITE : UVM_READ;
    rw.data=uvm_reg_data_t'(t.wr ? t.wdata : t.rdata);
    rw.status=t.err ? UVM_NOT_OK : UVM_IS_OK;
  endfunction
endclass

class apb_env extends uvm_env;
  `uvm_component_utils(apb_env)
  apb_agent agent;
  apb_checker sb;
  ctrl_adapter adapter;
  ctrl_block model;
  function new(string name,uvm_component parent); super.new(name,parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    agent=apb_agent::type_id::create("agent",this);
    sb=apb_checker::type_id::create("sb",this);
    adapter=ctrl_adapter::type_id::create("adapter");
    model=ctrl_block::type_id::create("model"); model.build();
  endfunction
  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    agent.mon.ap.connect(sb.bus);
    if(agent.get_is_active()==UVM_ACTIVE) begin
      model.default_map.set_sequencer(agent.sqr,adapter);
      model.default_map.set_auto_predict(1);
    end
  endfunction
endclass
