// Dual-clock, first-word fall-through FIFO. DEPTH = 2**ADDR_BITS, ADDR_BITS >= 2.
module async_fifo #(
    parameter int WIDTH = 32,
    parameter int ADDR_BITS = 4
) (
    input  logic rst_n,
    input  logic wclk, wvalid,
    input  logic [WIDTH-1:0] wdata,
    output logic wready,
    input  logic rclk, rready,
    output logic [WIDTH-1:0] rdata,
    output logic rvalid
);
    localparam int DEPTH = 1 << ADDR_BITS;
    localparam logic [ADDR_BITS:0] FULL_MASK = {2'b11, {(ADDR_BITS-1){1'b0}}};
    logic [WIDTH-1:0] mem [0:DEPTH-1];
    logic [ADDR_BITS:0] wbin, rbin, wgray, rgray;

    // Asynchronous assertion, synchronous release in each domain.
    (* ASYNC_REG = "TRUE" *) logic [1:0] wreset_pipe, rreset_pipe;
    always_ff @(posedge wclk or negedge rst_n)
        if (!rst_n) wreset_pipe <= '0;
        else wreset_pipe <= {wreset_pipe[0], 1'b1};
    always_ff @(posedge rclk or negedge rst_n)
        if (!rst_n) rreset_pipe <= '0;
        else rreset_pipe <= {rreset_pipe[0], 1'b1};

    wire wrst_n = wreset_pipe[1];
    wire rrst_n = rreset_pipe[1];
    (* ASYNC_REG = "TRUE" *) logic [ADDR_BITS:0] rq1_wgray, rq2_wgray;
    (* ASYNC_REG = "TRUE" *) logic [ADDR_BITS:0] wq1_rgray, wq2_rgray;

    function automatic [ADDR_BITS:0] gray(input logic [ADDR_BITS:0] p);
        gray = p ^ (p >> 1);
    endfunction

    // Exactly one lap apart in binary inverts the two high Gray bits.
    assign wready = wrst_n && (wgray != (wq2_rgray ^ FULL_MASK));
    assign rvalid = rrst_n && (rgray != rq2_wgray);
    assign rdata = mem[rbin[ADDR_BITS-1:0]];

    always_ff @(posedge wclk)
        if (wvalid && wready) mem[wbin[ADDR_BITS-1:0]] <= wdata;

    always_ff @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            wbin <= '0;
            wgray <= '0;
            wq1_rgray <= '0;
            wq2_rgray <= '0;
        end else begin
            wq1_rgray <= rgray;
            wq2_rgray <= wq1_rgray;
            if (wvalid && wready) begin
                wbin <= wbin + 1'b1;
                wgray <= gray(wbin + 1'b1);
            end
        end
    end

    always_ff @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            rbin <= '0;
            rgray <= '0;
            rq1_wgray <= '0;
            rq2_wgray <= '0;
        end else begin
            rq1_wgray <= wgray;
            rq2_wgray <= rq1_wgray;
            if (rvalid && rready) begin
                rbin <= rbin + 1'b1;
                rgray <= gray(rbin + 1'b1);
            end
        end
    end

`ifdef VERILATOR
    // Only source pointers change by at most one bit. Receivers may skip codes.
    assert property (@(posedge wclk) disable iff (!wreset_pipe[1])
        1'b1 |=> $onehot0(wgray ^ $past(wgray)));
    assert property (@(posedge rclk) disable iff (!rreset_pipe[1])
        1'b1 |=> $onehot0(rgray ^ $past(rgray)));
    assert property (@(posedge rclk) disable iff (!rreset_pipe[1])
        rvalid && !rready |=> rvalid && $stable(rdata));
`endif
endmodule
