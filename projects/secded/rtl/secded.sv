// Independent write encoder and read decoder for a 32-bit memory.
// Bits 31:0 are payload, 37:32 are Hamming checks, 38 is overall parity.
module secded (
    input  logic [31:0] data_i,
    output logic [38:0] code_o,
    input  logic [38:0] code_i,
    output logic [31:0] data_o,
    output logic corrected_o,
    output logic uncorrectable_o
);
    // Non-power-of-two Hamming positions label payload columns, in order.
    function automatic [5:0] checks(input logic [31:0] data);
        integer bit_index;
        begin
            checks = '0;
            bit_index = 0;
            for (integer pos = 1; pos <= 38; pos = pos + 1) begin
                if ((pos & (pos-1)) != 0) begin
                    if (data[bit_index]) checks = checks ^ pos[5:0];
                    bit_index = bit_index + 1;
                end
            end
        end
    endfunction

    wire [5:0] parity = checks(data_i);
    assign code_o = {^{parity, data_i}, parity, data_i};

    wire [5:0] syndrome = checks(code_i[31:0]) ^ code_i[37:32];
    wire odd = ^code_i;
    assign corrected_o = odd && (syndrome <= 38);
    assign uncorrectable_o = (syndrome != 0) && !corrected_o;

    integer idx;
    always_comb begin
        data_o = code_i[31:0];
        idx = 0;
        for (integer p = 1; p <= 38; p = p + 1) begin
            if ((p & (p-1)) != 0) begin
                if (corrected_o && syndrome == p[5:0])
                    data_o[idx] = ~code_i[idx];
                idx = idx + 1;
            end
        end
    end
endmodule
