// =============================================================================
// axi4_seq_item.svh - one AXI4 BURST (read or write)
//
// The same class is used for:
//   * stimulus    (sequence -> driver): the rand fields + timing knobs
//   * observation (monitor  -> scoreboard/coverage): + response + annotations
// =============================================================================
class axi4_seq_item extends uvm_sequence_item;

  // ---------------- address / control ----------------
  rand axi4_dir_e        dir;
  rand bit [AXI4_ID_W-1:0] id;
  rand bit [31:0]        addr;
  rand bit [7:0]         len;      // beats - 1
  rand bit [2:0]         size;     // bytes per beat = 2**size
  rand axi4_burst_e      burst;
  rand bit               lock;
  rand bit [3:0]         cache;
  rand bit [2:0]         prot;
  rand bit [3:0]         qos;

  // ---------------- write data ----------------
  rand bit [31:0]        data[];
  bit      [3:0]         strb[];   // computed in post_randomize from valid lanes
  rand bit               rand_strb; // 1: random subset of the valid lanes

  // ---------------- timing knobs (driver) ----------------
  rand int unsigned      addr_delay;      // idle cycles before AxVALID
  rand int unsigned      beat_delay[];    // idle cycles before each WVALID
  rand bit               w_first;         // allow W beats before AW is accepted

  // ---------------- constraint switches (not random) ----------------
  bit                    legal = 1'b1;    // 0: allow protocol-illegal bursts
  int unsigned           max_delay = 3;

  // ---------------- response (driver / monitor) ----------------
  axi4_resp_e            bresp;
  bit [31:0]             rdata[$];
  axi4_resp_e            rresp[$];

  // ---------------- monitor annotations ----------------
  longint unsigned       cyc_addr;        // address handshake cycle
  longint unsigned       cyc_beat[$];     // handshake cycle of every data beat
  longint unsigned       cyc_resp;        // B handshake / last R beat cycle
  int unsigned           addr_wait;       // cycles AxVALID waited for AxREADY
  int unsigned           resp_stall;      // cycles B/R waited for xREADY
  int unsigned           outstanding;     // same-direction bursts in flight at start
  bit                    w_before_aw;     // first W beat seen before AW
  bit                    overlapped;      // other direction busy during this burst

  // driver-private bookkeeping
  bit                    drv_aw_sent;

  `uvm_object_utils_begin(axi4_seq_item)
    `uvm_field_enum(axi4_dir_e, dir, UVM_ALL_ON)
    `uvm_field_int(id, UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(addr, UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(len, UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(size, UVM_ALL_ON | UVM_DEC)
    `uvm_field_enum(axi4_burst_e, burst, UVM_ALL_ON)
    `uvm_field_int(lock, UVM_ALL_ON | UVM_NOCOMPARE)
    `uvm_field_int(cache, UVM_ALL_ON | UVM_NOCOMPARE)
    `uvm_field_int(prot, UVM_ALL_ON | UVM_NOCOMPARE)
    `uvm_field_int(qos, UVM_ALL_ON | UVM_NOCOMPARE)
    `uvm_field_array_int(data, UVM_ALL_ON | UVM_HEX)
    `uvm_field_array_int(strb, UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(addr_delay, UVM_ALL_ON | UVM_NOCOMPARE)
    `uvm_field_array_int(beat_delay, UVM_ALL_ON | UVM_NOCOMPARE)
    `uvm_field_enum(axi4_resp_e, bresp, UVM_ALL_ON)
    `uvm_field_queue_int(rdata, UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(cyc_addr, UVM_ALL_ON | UVM_NOCOMPARE)
    `uvm_field_int(cyc_resp, UVM_ALL_ON | UVM_NOCOMPARE)
    `uvm_field_int(outstanding, UVM_ALL_ON | UVM_NOCOMPARE)
  `uvm_object_utils_end

  function new(string name = "axi4_seq_item");
    super.new(name);
  endfunction

  // ===========================================================================
  // Constraints
  // ===========================================================================
  // --- protocol legality (relaxed when legal == 0) ---
  constraint c_legal_burst { legal -> burst != AXI4_BURST_RSVD; }
  constraint c_legal_size  { legal -> size <= 3'd2; }
  constraint c_legal_wrap  {
    (legal && burst == AXI4_WRAP) -> (len inside {8'd1, 8'd3, 8'd7, 8'd15});
    (legal && burst == AXI4_WRAP) -> ((addr & ((32'd1 << size) - 32'd1)) == 32'd0);
  }
  constraint c_legal_fixed { (legal && burst == AXI4_FIXED) -> len <= 8'd15; }
  // INCR bursts must not cross a 4 KB boundary (A3.4.1)
  constraint c_legal_4k {
    (legal && burst == AXI4_INCR) ->
      (((addr & ~((32'd1 << size) - 32'd1)) & 32'hFFF) + ((32'(len) + 32'd1) << size)) <= 32'h1000;
  }
  constraint c_sideband { lock == 1'b0; soft cache == 4'h0; soft prot == 3'h0; soft qos == 4'h0; }

  // --- array sizes ---
  constraint c_arrays {
    (dir == AXI4_WRITE) -> data.size() == 32'(len) + 1;
    (dir == AXI4_READ)  -> data.size() == 0;
    beat_delay.size() == data.size();
  }

  // --- default distributions (sequences override with inline constraints) ---
  constraint c_dist_burst { soft burst dist {AXI4_INCR := 60, AXI4_WRAP := 25, AXI4_FIXED := 15}; }
  constraint c_dist_size  { soft size  dist {3'd2 := 60, 3'd1 := 20, 3'd0 := 20}; }
  constraint c_dist_len   { soft len   dist {8'd0 := 15, [8'd1:8'd3] := 25, [8'd4:8'd15] := 35,
                                             [8'd16:8'd63] := 18, [8'd64:8'd255] := 7}; }
  constraint c_dist_delay {
    addr_delay <= max_delay;
    foreach (beat_delay[i]) beat_delay[i] <= max_delay;
    soft addr_delay dist {0 := 70, [1:3] := 30};
    foreach (beat_delay[i]) soft beat_delay[i] dist {0 := 80, [1:3] := 20};
  }
  constraint c_misc { soft rand_strb dist {1'b0 := 80, 1'b1 := 20}; soft w_first dist {1'b0 := 90, 1'b1 := 10}; }

  // Order the solver: decide the shape first, then the payload
  constraint c_order { solve burst before addr; solve size before addr; solve len before addr; }

  // ===========================================================================
  // Helpers
  // ===========================================================================
  function void post_randomize();
    strb = new[data.size()];
    foreach (strb[i]) begin
      bit [3:0] lanes = axi4_lane_mask(beat_addr(i), size);
      strb[i] = rand_strb ? (lanes & 4'($urandom_range(15))) : lanes;
    end
  endfunction

  function int unsigned num_beats();
    return int'(len) + 1;
  endfunction

  function bit [31:0] beat_addr(int unsigned n);
    return axi4_beat_addr(addr, burst, size, len, n);
  endfunction

  function bit is_write();
    return dir == AXI4_WRITE;
  endfunction

  // Monitor helpers (dynamic arrays grow one beat at a time)
  function void push_wbeat(bit [31:0] d, bit [3:0] s, longint unsigned cyc);
    data = new[data.size() + 1](data);
    strb = new[strb.size() + 1](strb);
    data[data.size() - 1] = d;
    strb[strb.size() - 1] = s;
    cyc_beat.push_back(cyc);
  endfunction

  function bit wdata_complete();
    return data.size() == num_beats();
  endfunction

  // Single-line summary - used in every log message (grep-friendly)
  virtual function string convert2string();
    string s;
    s = $sformatf("%s id=%0h addr=%08h len=%0d size=%0d %s", dir.name(), id, addr, len, size, burst.name());
    if (dir == AXI4_WRITE) s = {s, $sformatf(" bresp=%s", bresp.name())};
    else if (rresp.size() > 0) s = {s, $sformatf(" rresp0=%s", rresp[0].name())};
    return s;
  endfunction

endclass : axi4_seq_item
