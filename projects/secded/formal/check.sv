// Any two indices, including a sentinel (39..63) meaning no bit selected.
// Equal selections cancel. This spans all masks of weight zero, one and two.
module check_ecc(input [31:0] data, input [5:0] a, b, output ok);
    wire [38:0] code;
    wire [38:0] mask = (39'b1 << a) ^ (39'b1 << b);
    wire [31:0] result;
    wire corrected, detected;
    secded dut(data, code, code ^ mask, result, corrected, detected);
    wire single_error = (a < 39) ^ (b < 39);
    wire double_error = (a < 39) && (b < 39) && a != b;
    assign ok = (corrected == single_error) && (detected == double_error)
                && (double_error || data == result);
endmodule
