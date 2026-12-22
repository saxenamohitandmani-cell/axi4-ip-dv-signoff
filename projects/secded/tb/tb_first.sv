// Start here. No clock, classes or UVM are needed for this combinational DUT.
module tb_first;
    logic [31:0] data_i, data_o;
    logic [38:0] code_i, code_o, mask;
    logic corrected_o, uncorrectable_o;
    secded dut (.*);

    initial begin
        if (!$value$plusargs("word=%h", data_i)) data_i = 32'h12345678;
        if (!$value$plusargs("mask=%h", mask)) mask = 39'h1;
        if ($countones(mask) > 2) $fatal(1, "Choose at most two set bits");
        $dumpfile("first.vcd");
        $dumpvars(0, tb_first);
        #1;
        $display("1  Write     data=%08h    encoded=%010h", data_i, code_o);
        code_i = code_o ^ mask;
        #1;
        $display("2  Read      mask=%010h  received=%010h", mask, code_i);
        $display("3  Decode    data=%08h    corrected=%b  uncorrectable=%b",
                 data_o, corrected_o, uncorrectable_o);
        if (corrected_o !== ($countones(mask) == 1) ||
            uncorrectable_o !== ($countones(mask) == 2) ||
            (!uncorrectable_o && data_o !== data_i)) $fatal(1, "Mismatch");
        if (uncorrectable_o) $display("Discard the data. Two bits changed.");
        $display("PASS first");
        $finish;
    end
endmodule
