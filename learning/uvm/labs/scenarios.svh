class bus_sequence extends uvm_sequence #(apb_item);
  `uvm_object_utils(bus_sequence)
  int lab;
  function new(string name="bus_sequence"); super.new(name); endfunction
  virtual function bit [7:0] signature();return 8'h11;endfunction
  task transfer(bit wr, bit [7:0] addr, bit [31:0] data=0);
    apb_item t;
    t=apb_item::type_id::create("req");
    start_item(t);
    t.wr=wr; t.addr=addr; t.wdata=data;
    finish_item(t);
  endtask
  task body();
    case(lab)
      1: begin transfer(1,0,{24'h0,signature()}); transfer(0,0); end
      2: begin transfer(1,0,'h5A); transfer(0,0); end
      3: begin transfer(1,0,'h12); transfer(1,0,'h34); transfer(0,0); end
      4: begin
          transfer(1,4,'h2A); transfer(1,4,'h6B); transfer(1,4,'hEE);
          transfer(0,8); transfer(0,4); transfer(0,4); transfer(0,4); transfer(0,8);
        end
      6: begin transfer(0,12); transfer(1,12,5); transfer(0,12); end
      7: begin
          apb_item t;
          transfer(1,8,'h01);            // read-only count
          transfer(0,8);                // unchanged
          t=apb_item::type_id::create("unmapped");
          start_item(t);
          if (!t.randomize() with {
              addr inside {[8'h10:8'hfc]}; wr==1; wdata==32'hbeef;
          }) `uvm_fatal("RAND","Could not generate unmapped write")
          finish_item(t);
          transfer(0,t.addr);            // read the same invalid offset
          transfer(0,0);                 // CTRL should still be clear
        end
      default: `uvm_fatal("LAB","Unexpected sequence selection")
    endcase
  endtask
endclass

class special_sequence extends bus_sequence;
  `uvm_object_utils(special_sequence)
  function new(string name="special_sequence");super.new(name);endfunction
  virtual function bit [7:0] signature();return 8'hA5;endfunction
endclass

class learning_test extends uvm_test;
  `uvm_component_utils(learning_test)
  apb_env env;
  agent_cfg cfg;
  int lab, expected_transfers;
  function new(string name,uvm_component parent);super.new(name,parent);endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(!$value$plusargs("LAB=%d",lab)) lab=1;
    if(lab<1 || lab>7) `uvm_fatal("LAB","Choose 1 to 7")
    cfg=agent_cfg::type_id::create("cfg");
    if(!uvm_config_db#(virtual apb_if)::get(this,"","vif",cfg.vif))
      `uvm_fatal("VIF","No APB interface")
    if($test$plusargs("FAULT")) cfg.fault=lab;
    if(lab==1 && cfg.fault==0)
      bus_sequence::type_id::set_type_override(special_sequence::get_type());
    uvm_config_db#(agent_cfg)::set(this,"env.agent","cfg",cfg);
    env=apb_env::type_id::create("env",this);
  endfunction

  task run_phase(uvm_phase phase);
    bus_sequence seq;
    uvm_status_e status;
    uvm_reg_data_t rd;
    virtual apb_if p;
    p=cfg.vif;
    phase.raise_objection(this,"running exercise");
    @(posedge p.clk);
    while(!p.rst_n) @(posedge p.clk);
    env.model.reset();
    case(lab)
      3,6:expected_transfers=3;
      4:expected_transfers=8;
      7:expected_transfers=5;
      default:expected_transfers=2;
    endcase
    if (lab==5) begin
      env.model.ctrl.write(status,'hD6,UVM_FRONTDOOR);
      if(status!=UVM_IS_OK) `uvm_error("RAL_WRITE","Bus failure")
      if(env.model.ctrl.get_mirrored_value()!='hD6)
        `uvm_error("PREDICT","Write mirror incorrect")
      env.model.ctrl.read(status,rd,UVM_FRONTDOOR);
      `uvm_info("RAL",$sformatf("read=%08h mirror=%08h",rd,env.model.ctrl.get_mirrored_value()),UVM_LOW)
      if(status!=UVM_IS_OK || rd!=='hD6)
        `uvm_error("RAL_DATA",$sformatf("expected d6, got %0h",rd))
    end else begin
      seq=bus_sequence::type_id::create("seq");
      seq.lab=lab;
      `uvm_info("SEQUENCE",seq.get_type_name(),UVM_LOW)
      seq.start(env.agent.sqr);
    end
    // Driver acknowledges on the falling edge after the monitor broadcast.
    if(env.sb.history.size()!=expected_transfers)
      `uvm_error("COUNT","Unexpected number of observed completions")
    else begin
      if(lab==1 && env.sb.history[0].wdata!==32'hA5)
        `uvm_error("FACTORY","Expected the A5 signature from special_sequence")
      if(lab==3 && (env.sb.history[0]==env.sb.history[1] ||
            env.sb.history[0].wdata!==32'h12 || env.sb.history[1].wdata!==32'h34))
        `uvm_error("ALIAS","Earlier observation was mutated after publication")
      if(lab==4 && env.sb.rejected!=2)
        `uvm_error("REJECT","Expected overflow and underflow errors")
    end
    phase.drop_objection(this,"exercise complete");
  endtask
endclass
