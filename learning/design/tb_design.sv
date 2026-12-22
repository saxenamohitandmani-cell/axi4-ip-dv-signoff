module tb_design;
    bit clk, rst_n, valid, ready, last;
    bit [7:0] data;
    logic parity, in_ready, out_valid, busy;
    logic [7:0] q, out_data;
    logic [3:0] packets;
    int step;
    parity8 a(.*);
    enabled_reg b(.enable(valid), .*);
    stream_slot c(.in_valid(valid), .out_ready(ready), .*);
    packet_tracker d(.*);
    always #5 clk = !clk;

    // Drive on the falling edge. Check a time unit after the next rising edge.
    task automatic tick(input bit reset_n, v, r, eop, input bit [7:0] word);
        @(negedge clk);
        rst_n = reset_n;
        valid = v;
        ready = r;
        last = eop;
        data = word;
        @(posedge clk);
        #1;
    endtask

    task automatic check_slot(input bit v, input bit [7:0] word);
        $display("after edge: in_ready=%b out_valid=%b out_data=%h", in_ready, out_valid, out_data);
        if (out_valid !== v || (v && out_data !== word))
            $fatal(1, "step 3 expected valid=%b word=%h", v, word);
    endtask

    initial begin
        if (!$value$plusargs("step=%d", step)) step = 0;
        if (step < 0 || step > 4) $fatal(1, "Use STEP=0..4");
        $dumpfile("design.vcd");
        $dumpvars(0, tb_design);
        if (step == 0 || step == 1) begin
            for (int i = 0; i < 256; i++) begin
                data = i[7:0];
                #1;
                if (parity !== 1'($countones(data) % 2))
                    $fatal(1, "step 1 data=%b ones=%0d parity=%b", data, $countones(data), parity);
            end
            $display("PASS step 1: all 256 inputs");
        end
        if (step == 0 || step == 2) begin
            tick(0,1,0,0,'1);
            if (q !== 0) $fatal(1, "step 2 reset beats enable");
            tick(1,1,0,0,8'ha5);
            if (q !== 8'ha5) $fatal(1, "step 2 capture A5");
            tick(1,0,0,0,8'h3c);
            if (q !== 8'ha5) $fatal(1, "step 2 hold A5");
            tick(0,0,0,0,0);
            if (q !== 0) $fatal(1, "step 2 clear stored data");
            $display("PASS step 2: reset, capture, hold, clear");
        end
        if (step == 0 || step == 3) begin
            tick(0,0,0,0,0);
            check_slot(0,0);
            if (in_ready !== 0) $fatal(1, "step 3 ready during reset");
            tick(1,0,0,0,0);
            if (in_ready !== 1) $fatal(1, "step 3 empty slot must accept");
            tick(1,1,0,0,8'ha5);
            check_slot(1,8'ha5);
            if (in_ready !== 0) $fatal(1, "step 3 full and stalled");
            tick(1,1,0,0,8'h3c);
            check_slot(1,8'ha5);
            tick(1,1,1,0,8'h3c);
            check_slot(1,8'h3c);
            if (in_ready !== 1) $fatal(1, "step 3 replacement blocked");
            tick(1,0,1,0,0);
            check_slot(0,0);
            $display("PASS step 3: fill, stall, replace, drain");
        end
        if (step == 0 || step == 4) begin
            tick(0,1,1,1,0);
            if ({busy,packets} !== 0) $fatal(1, "step 4 reset");
            tick(1,1,1,0,0);
            if ({busy,packets} !== 5'h10) $fatal(1, "step 4 enter packet");
            tick(1,1,0,1,0);
            if ({busy,packets} !== 5'h10) $fatal(1, "step 4 stalled last");
            tick(1,1,1,1,0);
            if ({busy,packets} !== 1) $fatal(1, "step 4 finish");
            tick(1,0,1,1,0);
            if ({busy,packets} !== 1) $fatal(1, "step 4 invalid beat");
            repeat (15) tick(1,1,1,1,0);
            if ({busy,packets} !== 0) $fatal(1, "step 4 wrap after 16 packets");
            $display("PASS step 4: packet boundaries and counter wrap");
        end
        $finish;
    end
endmodule
