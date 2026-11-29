// =============================================================================
// axi4_knobs.svh - stimulus "knobs" (weights / percentages)
//
// Every knob can be overridden from the command line:
//     +KNOB_W_WRAP=80 +KNOB_NUM_TXN=1000
//
// Tests set a *profile* (e.g. wrap-heavy) and the command line wins.
// The AI-assisted coverage closure loop (ai/cdg_loop.py) works by editing
// exactly these knobs between regression iterations - this is what
// "coverage-directed generation" means in practice.
// =============================================================================
class axi4_knobs extends uvm_object;
  `uvm_object_utils(axi4_knobs)

  int unsigned num_txn          = 200;
  int unsigned wr_pct           = 50;
  // burst type weights
  int unsigned w_fixed          = 15;
  int unsigned w_incr           = 60;
  int unsigned w_wrap           = 25;
  // size weights
  int unsigned w_size0          = 20;
  int unsigned w_size1          = 20;
  int unsigned w_size2          = 60;
  // length weights
  int unsigned w_len_1          = 15;
  int unsigned w_len_2_4        = 25;
  int unsigned w_len_5_16       = 35;
  int unsigned w_len_17_64      = 18;
  int unsigned w_len_65_256     = 7;
  // misc percentages
  int unsigned unaligned_pct    = 20;
  int unsigned rand_strb_pct    = 20;
  int unsigned w_first_pct      = 10;
  int unsigned hot_pct          = 0;     // % of bursts aimed at a 256-byte hot spot
  int unsigned max_delay        = 3;
  int unsigned id_max           = 15;
  // agent behaviour
  int unsigned bready_stall_pct = 20;
  int unsigned rready_stall_pct = 20;
  int unsigned max_outstanding  = 8;

  function new(string name = "axi4_knobs");
    super.new(name);
  endfunction

  `define AXI4_KNOB(NAME, FIELD) \
    if ($value$plusargs({"KNOB_", NAME, "=%d"}, val)) begin FIELD = val; s = {s, $sformatf(" %s=%0d", NAME, val)}; end

  function void load_plusargs();
    int unsigned val;
    string s = "";
    `AXI4_KNOB("NUM_TXN", num_txn)
    `AXI4_KNOB("WR_PCT", wr_pct)
    `AXI4_KNOB("W_FIXED", w_fixed)
    `AXI4_KNOB("W_INCR", w_incr)
    `AXI4_KNOB("W_WRAP", w_wrap)
    `AXI4_KNOB("W_SIZE0", w_size0)
    `AXI4_KNOB("W_SIZE1", w_size1)
    `AXI4_KNOB("W_SIZE2", w_size2)
    `AXI4_KNOB("W_LEN_1", w_len_1)
    `AXI4_KNOB("W_LEN_2_4", w_len_2_4)
    `AXI4_KNOB("W_LEN_5_16", w_len_5_16)
    `AXI4_KNOB("W_LEN_17_64", w_len_17_64)
    `AXI4_KNOB("W_LEN_65_256", w_len_65_256)
    `AXI4_KNOB("UNALIGNED_PCT", unaligned_pct)
    `AXI4_KNOB("RAND_STRB_PCT", rand_strb_pct)
    `AXI4_KNOB("W_FIRST_PCT", w_first_pct)
    `AXI4_KNOB("HOT_PCT", hot_pct)
    `AXI4_KNOB("MAX_DELAY", max_delay)
    `AXI4_KNOB("ID_MAX", id_max)
    `AXI4_KNOB("BREADY_STALL_PCT", bready_stall_pct)
    `AXI4_KNOB("RREADY_STALL_PCT", rready_stall_pct)
    `AXI4_KNOB("MAX_OUTSTANDING", max_outstanding)
    if (s != "") `uvm_info("KNOBS", {"command-line overrides:", s}, UVM_LOW)
    if (w_fixed + w_incr + w_wrap == 0) `uvm_fatal("KNOBS", "all burst weights are 0")
    if (bready_stall_pct > 95 || rready_stall_pct > 95) `uvm_fatal("KNOBS", "stall pct > 95 would starve the DUT")
  endfunction

  `undef AXI4_KNOB

  virtual function string convert2string();
    return $sformatf({"num_txn=%0d wr_pct=%0d burst(F/I/W)=%0d/%0d/%0d size(1/2/4B)=%0d/%0d/%0d ",
                      "len(1/2-4/5-16/17-64/65-256)=%0d/%0d/%0d/%0d/%0d unal=%0d%% rstrb=%0d%% ",
                      "wfirst=%0d%% hot=%0d%% delay<=%0d stall(B/R)=%0d/%0d%% outst=%0d"},
                     num_txn, wr_pct, w_fixed, w_incr, w_wrap, w_size0, w_size1, w_size2,
                     w_len_1, w_len_2_4, w_len_5_16, w_len_17_64, w_len_65_256,
                     unaligned_pct, rand_strb_pct, w_first_pct, hot_pct, max_delay,
                     bready_stall_pct, rready_stall_pct, max_outstanding);
  endfunction

endclass : axi4_knobs
