// Four small circuits. Compare one module at a time after attempting it.
module parity8(input logic [7:0] data, output logic parity);
    assign parity = ^data;
endmodule

module enabled_reg(input logic clk, rst_n, enable,
                   input logic [7:0] data, output logic [7:0] q);
    always_ff @(posedge clk) begin
        if (!rst_n) q <= '0;
        else if (enable) q <= data;
    end
endmodule

module stream_slot(input logic clk, rst_n, in_valid, out_ready,
                   input logic [7:0] data, output logic in_ready, out_valid,
                   output logic [7:0] out_data);
    // Replace the outgoing word on the very edge that consumes it.
    assign in_ready = rst_n && (!out_valid || out_ready);
    always_ff @(posedge clk) begin
        if (!rst_n) out_valid <= 0;
        else if (in_ready) begin
            out_valid <= in_valid;
            if (in_valid) out_data <= data;
        end
    end
endmodule

module packet_tracker(input logic clk, rst_n, valid, ready, last,
                      output logic busy, output logic [3:0] packets);
    typedef enum logic {IDLE, RECEIVING} state_t;
    state_t state;
    assign busy = state == RECEIVING;
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state <= IDLE;
            packets <= 0;
        end else if (valid && ready) begin
            state <= last ? IDLE : RECEIVING;
            if (last) packets <= packets + 1'b1;
        end
    end
endmodule
