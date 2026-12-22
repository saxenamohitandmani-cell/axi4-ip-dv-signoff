module tb_secded;
    logic [31:0] data_i, data_o;
    logic [38:0] code_i, code_o;
    logic corrected_o, uncorrectable_o;
    secded dut (.*);
    int unsigned seed, clean, singles, doubles;
    logic [31:0] payload;

    // Independent parity equations. Each mask selects one parity group.
    function automatic logic [38:0] reference(input logic [31:0] word);
        logic [5:0] h;
        h[0] = ^(word & 32'h56aa_ad5b);
        h[1] = ^(word & 32'h9b33_366d);
        h[2] = ^(word & 32'he3c3_c78e);
        h[3] = ^(word & 32'h03fc_07f0);
        h[4] = ^(word & 32'h03ff_f800);
        h[5] = ^(word & 32'hfc00_0000);
        return {^{h, word}, h, word};
    endfunction

    task automatic inject(input logic [38:0] mask, input int faults);
        code_i = code_o ^ mask;
        #1;
        if ({corrected_o, uncorrectable_o} !== {faults == 1, faults == 2} ||
            (faults < 2 && data_o !== data_i))
            $fatal(1, "seed=%0d data=%h mask=%h result=%h corrected=%b uncorrectable=%b",
                   seed, data_i, mask, data_o, corrected_o, uncorrectable_o);
        case (faults)
            0: clean++;
            1: singles++;
            2: doubles++;
            default: $fatal(1, "bad stimulus");
        endcase
    endtask

    initial begin
        if (!$value$plusargs("seed=%d", seed)) seed = 1;
        if ($test$plusargs("waves")) begin
            $dumpfile("secded.vcd");
            $dumpvars(0, tb_secded);
        end
        payload = $urandom(seed);
        clean = 0;
        singles = 0;
        doubles = 0;
        for (int sample = 0; sample < 36; sample++) begin
            case (sample)
                0: data_i = '0;
                1: data_i = '1;
                2: data_i = 32'haaaa_aaaa;
                3: data_i = 32'h5555_5555;
                default: data_i = payload;
            endcase
            #1;
            if (code_o !== reference(data_i))
                $fatal(1, "encoder data=%h expected=%h got=%h", data_i, reference(data_i), code_o);
            inject('0, 0);
            for (int i = 0; i < 39; i++) begin
                inject(39'b1 << i, 1);
                for (int j = i+1; j < 39; j++)
                    inject((39'b1 << i) | (39'b1 << j), 2);
            end
            payload = $urandom;
        end
        if (clean != 36 || singles != 36*39 || doubles != 36*741)
            $fatal(1, "incomplete fault campaign");
        $display("PASS secded seed=%0d clean=%0d single=%0d double=%0d", seed, clean, singles, doubles);
        $finish;
    end
endmodule
