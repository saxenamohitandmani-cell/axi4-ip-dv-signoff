// =============================================================================
// axi4_mem_slave.sv  -  TOP LEVEL
//
// AXI4 (full) slave with an on-chip SRAM and a small CSR block.
// See docs/01_spec.md for the complete specification.
//
//   Memory map (32-bit address)
//     0x0000_0000 .. 2**MEM_ADDR_W-1   SRAM   (default 4 KB)
//     CSR_BASE    .. CSR_BASE+0xFFF    CSRs   (default 0x0001_0000)
//     anything else                    DECERR
//
//   Block diagram
//
//     AW --> [AW FIFO] --> wr_ctrl --+--> RAM (write port)
//     W  ------------------> |       +--> CSR (write port)
//     B  <------------------ +
//
//     AR --> [AR FIFO] --> rd_ctrl <----- RAM (read port)
//     R  <------------------ +     <----- CSR (read port)
//
// Read and write paths are fully independent; each processes its bursts
// strictly in order, so responses are always returned in request order
// (which is trivially legal for any mix of IDs).
// =============================================================================
`default_nettype none

module axi4_mem_slave
#(
  parameter int          ID_W        = 4,
  parameter int          MEM_ADDR_W  = 12,             // SRAM = 2**MEM_ADDR_W bytes
  parameter int          OUTSTANDING = 4,              // AW / AR FIFO depth (power of 2)
  parameter logic [31:0] CSR_BASE    = 32'h0001_0000   // 4 KB aligned, above SRAM
) (
  input  wire logic             aclk,
  input  wire logic             aresetn,

  // ---------------- write address channel ----------------
  input  wire logic [ID_W-1:0]  s_axi_awid,
  input  wire logic [31:0]      s_axi_awaddr,
  input  wire logic [7:0]       s_axi_awlen,
  input  wire logic [2:0]       s_axi_awsize,
  input  wire logic [1:0]       s_axi_awburst,
  input  wire logic             s_axi_awlock,
  input  wire logic [3:0]       s_axi_awcache,
  input  wire logic [2:0]       s_axi_awprot,
  input  wire logic [3:0]       s_axi_awqos,
  input  wire logic             s_axi_awvalid,
  output logic                  s_axi_awready,
  // ---------------- write data channel -------------------
  input  wire logic [31:0]      s_axi_wdata,
  input  wire logic [3:0]       s_axi_wstrb,
  input  wire logic             s_axi_wlast,
  input  wire logic             s_axi_wvalid,
  output logic                  s_axi_wready,
  // ---------------- write response channel ---------------
  output logic [ID_W-1:0]       s_axi_bid,
  output logic [1:0]            s_axi_bresp,
  output logic                  s_axi_bvalid,
  input  wire logic             s_axi_bready,
  // ---------------- read address channel -----------------
  input  wire logic [ID_W-1:0]  s_axi_arid,
  input  wire logic [31:0]      s_axi_araddr,
  input  wire logic [7:0]       s_axi_arlen,
  input  wire logic [2:0]       s_axi_arsize,
  input  wire logic [1:0]       s_axi_arburst,
  input  wire logic             s_axi_arlock,
  input  wire logic [3:0]       s_axi_arcache,
  input  wire logic [2:0]       s_axi_arprot,
  input  wire logic [3:0]       s_axi_arqos,
  input  wire logic             s_axi_arvalid,
  output logic                  s_axi_arready,
  // ---------------- read data channel --------------------
  output logic [ID_W-1:0]       s_axi_rid,
  output logic [31:0]           s_axi_rdata,
  output logic [1:0]            s_axi_rresp,
  output logic                  s_axi_rlast,
  output logic                  s_axi_rvalid,
  input  wire logic             s_axi_rready
);

  localparam int REQ_W       = ID_W + 32 + 8 + 3 + 2;
  localparam int WORD_ADDR_W = MEM_ADDR_W - 2;

  // Sideband signals that this IP intentionally ignores (see spec section 4.6)
  wire unused_ok = &{1'b0, s_axi_awlock, s_axi_awcache, s_axi_awprot, s_axi_awqos,
                     s_axi_arlock, s_axi_arcache, s_axi_arprot, s_axi_arqos,
                     s_axi_wlast};

  // ===========================================================================
  // AW FIFO
  // ===========================================================================
  logic              aw_full, aw_empty, aw_pop;
  logic [REQ_W-1:0]  aw_head;
  logic [$clog2(OUTSTANDING):0] aw_count;

  assign s_axi_awready = !aw_full;

  axi4_mem_fifo #(.WIDTH(REQ_W), .DEPTH(OUTSTANDING)) u_aw_fifo (
    .clk   (aclk),
    .rst_n (aresetn),
    .push  (s_axi_awvalid),
    .din   ({s_axi_awid, s_axi_awaddr, s_axi_awlen, s_axi_awsize, s_axi_awburst}),
    .pop   (aw_pop),
    .dout  (aw_head),
    .full  (aw_full),
    .empty (aw_empty),
    .count (aw_count)
  );

  // ===========================================================================
  // AR FIFO
  // ===========================================================================
  logic              ar_full, ar_empty, ar_pop;
  logic [REQ_W-1:0]  ar_head;
  logic [$clog2(OUTSTANDING):0] ar_count;

  assign s_axi_arready = !ar_full;

  axi4_mem_fifo #(.WIDTH(REQ_W), .DEPTH(OUTSTANDING)) u_ar_fifo (
    .clk   (aclk),
    .rst_n (aresetn),
    .push  (s_axi_arvalid),
    .din   ({s_axi_arid, s_axi_araddr, s_axi_arlen, s_axi_arsize, s_axi_arburst}),
    .pop   (ar_pop),
    .dout  (ar_head),
    .full  (ar_full),
    .empty (ar_empty),
    .count (ar_count)
  );

  // ===========================================================================
  // Shared resources
  // ===========================================================================
  logic                   mem_we;
  logic [WORD_ADDR_W-1:0] mem_waddr, mem_raddr;
  logic [31:0]            mem_wdata, mem_rdata;
  logic [3:0]             mem_wbe;

  logic                   csr_we;
  logic [11:0]            csr_waddr, csr_raddr;
  logic [31:0]            csr_wdata, csr_rdata;
  logic [3:0]             csr_wstrb;
  logic                   wr_protect;

  logic ev_wr_ok, ev_rd_ok;
  logic ev_w_slverr, ev_w_decerr, ev_r_slverr, ev_r_decerr;

  // ===========================================================================
  // Write controller
  // ===========================================================================
  axi4_mem_wr_ctrl #(.ID_W(ID_W), .MEM_ADDR_W(MEM_ADDR_W), .CSR_BASE(CSR_BASE)) u_wr_ctrl (
    .clk        (aclk),
    .rst_n      (aresetn),
    .aw_avail   (!aw_empty),
    .aw_id      (aw_head[REQ_W-1 -: ID_W]),
    .aw_addr    (aw_head[44:13]),
    .aw_len     (aw_head[12:5]),
    .aw_size    (aw_head[4:2]),
    .aw_burst   (aw_head[1:0]),
    .aw_pop     (aw_pop),
    .w_valid    (s_axi_wvalid),
    .w_data     (s_axi_wdata),
    .w_strb     (s_axi_wstrb),
    .w_ready    (s_axi_wready),
    .b_valid    (s_axi_bvalid),
    .b_id       (s_axi_bid),
    .b_resp     (s_axi_bresp),
    .b_ready    (s_axi_bready),
    .mem_we     (mem_we),
    .mem_waddr  (mem_waddr),
    .mem_wdata  (mem_wdata),
    .mem_wbe    (mem_wbe),
    .csr_we     (csr_we),
    .csr_waddr  (csr_waddr),
    .csr_wdata  (csr_wdata),
    .csr_wstrb  (csr_wstrb),
    .wr_protect (wr_protect),
    .ev_wr_ok   (ev_wr_ok),
    .ev_slverr  (ev_w_slverr),
    .ev_decerr  (ev_w_decerr)
  );

  // ===========================================================================
  // Read controller
  // ===========================================================================
  axi4_mem_rd_ctrl #(.ID_W(ID_W), .MEM_ADDR_W(MEM_ADDR_W), .CSR_BASE(CSR_BASE)) u_rd_ctrl (
    .clk        (aclk),
    .rst_n      (aresetn),
    .ar_avail   (!ar_empty),
    .ar_id      (ar_head[REQ_W-1 -: ID_W]),
    .ar_addr    (ar_head[44:13]),
    .ar_len     (ar_head[12:5]),
    .ar_size    (ar_head[4:2]),
    .ar_burst   (ar_head[1:0]),
    .ar_pop     (ar_pop),
    .r_valid    (s_axi_rvalid),
    .r_id       (s_axi_rid),
    .r_data     (s_axi_rdata),
    .r_resp     (s_axi_rresp),
    .r_last     (s_axi_rlast),
    .r_ready    (s_axi_rready),
    .mem_raddr  (mem_raddr),
    .mem_rdata  (mem_rdata),
    .csr_raddr  (csr_raddr),
    .csr_rdata  (csr_rdata),
    .ev_rd_ok   (ev_rd_ok),
    .ev_slverr  (ev_r_slverr),
    .ev_decerr  (ev_r_decerr)
  );

  // ===========================================================================
  // SRAM
  // ===========================================================================
  axi4_mem_ram #(.WORD_ADDR_W(WORD_ADDR_W)) u_ram (
    .clk   (aclk),
    .we    (mem_we),
    .waddr (mem_waddr),
    .wdata (mem_wdata),
    .wbe   (mem_wbe),
    .raddr (mem_raddr),
    .rdata (mem_rdata)
  );

  // ===========================================================================
  // CSRs
  // ===========================================================================
  axi4_mem_csr u_csr (
    .clk        (aclk),
    .rst_n      (aresetn),
    .we         (csr_we),
    .waddr      (csr_waddr),
    .wdata      (csr_wdata),
    .wstrb      (csr_wstrb),
    .raddr      (csr_raddr),
    .rdata      (csr_rdata),
    .ev_wr_ok   (ev_wr_ok),
    .ev_rd_ok   (ev_rd_ok),
    .ev_slverr  (ev_w_slverr | ev_r_slverr),
    .ev_decerr  (ev_w_decerr | ev_r_decerr),
    .wr_protect (wr_protect)
  );

endmodule : axi4_mem_slave

`default_nettype wire
