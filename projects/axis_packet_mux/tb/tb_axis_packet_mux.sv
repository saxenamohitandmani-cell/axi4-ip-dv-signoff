module tb_axis_packet_mux;
    bit clk, rst_n;
    logic [3:0] s_valid, s_last, s_ready;
    logic [127:0] s_data;
    logic [15:0] s_keep;
    logic m_valid, m_last, m_ready;
    logic [31:0] m_data;
    logic [3:0] m_keep;
    logic [1:0] m_id;
    axis_packet_mux dut (.*);
    always #5 clk = ~clk;

    typedef struct packed {
        logic last;
        logic [3:0] keep;
        logic [31:0] data;
    } beat_t;
    // Accepted traffic only. The scoreboard never reads the DUT's internals.
    beat_t pending[4][$];
    beat_t expected;
    bit slot_valid, in_packet;
    int owner, priority_lane;
    int remaining[4], sent[4], retired[4], stalls[4], partial[4], packets[4];
    int unsigned seed, gaps, contention, dropped, accepted, delivered;
    logic [3:0] taken;

    task automatic drive(input int cycle);
        rst_n = cycle >= 3 && cycle != 2000;
        m_ready = rst_n && (cycle < 70 || cycle >= 5000 ||
                    (cycle < 1980 && $urandom_range(99) < 65) ||
                    (cycle > 2000 && $urandom_range(99) < 65));
        for (int i = 0; i < 4; i++) begin
            if (!rst_n) begin
                s_valid[i] = 0;
                remaining[i] = 0;
            end else if (!s_valid[i] || taken[i]) begin
                // Saturated single-beat traffic first, then packets with bubbles.
                s_valid[i] = cycle < 70 || (cycle < 5000 && $urandom_range(99) < 75)
                             || (cycle >= 5000 && remaining[i] > 0);
                if (s_valid[i]) begin
                    if (remaining[i] == 0)
                        remaining[i] = cycle < 70 ? 1 : $urandom_range(8, 1);
                    s_last[i] = remaining[i] == 1;
                    s_keep[4*i+:4] = s_last[i] ? 4'($urandom_range(15, 1)) : 4'hf;
                    s_data[32*i+:32] = {i[1:0], sent[i][29:0]};
                    remaining[i]--;
                    sent[i]++;
                end
            end
        end
    endtask

    task automatic observe(input int cycle);
        int chosen;
        if (!rst_n) begin
            for (int i = 0; i < 4; i++) pending[i].delete();
            dropped = accepted - delivered;
            slot_valid = 0;
            in_packet = 0;
            priority_lane = 0;
            taken = 0;
            return;
        end
        if (m_valid !== slot_valid)
            $fatal(1, "valid mismatch cycle=%0d expected=%b got=%b", cycle, slot_valid, m_valid);
        if (m_valid) begin
            if (m_id !== owner[1:0] || {m_last,m_keep,m_data} !== expected)
                $fatal(1, "beat mismatch cycle=%0d lane=%0d expected=%h got lane=%0d beat=%h",
                       cycle, owner, expected, m_id, {m_last,m_keep,m_data});
            if (!m_ready) stalls[owner]++;
            else begin
                delivered++;
                retired[owner]++;
                if (m_last) begin
                    packets[owner]++;
                    if (m_keep != 4'hf) partial[owner]++;
                end
            end
        end
        if (cycle >= 5 && cycle < 70 && (!m_valid || m_id != 2'((cycle-5)%4)))
            $fatal(1, "round-robin order or throughput cycle=%0d", cycle);

        taken = s_valid & s_ready;
        for (int i = 0; i < 4; i++) begin
            if (s_ready[i] !== (pending[i].size() < 2))
                $fatal(1, "input capacity lane=%0d cycle=%0d", i, cycle);
        end

        // Predict the next output before enqueuing newly sampled inputs.
        if (!slot_valid || m_ready) begin
            chosen = -1;
            if (in_packet) begin
                if (pending[owner].size() != 0) chosen = owner;
                else gaps++;
            end else begin
                if (pending[0].size() > 0 && pending[1].size() > 0 &&
                    pending[2].size() > 0 && pending[3].size() > 0) contention++;
                for (int n = 0; n < 4; n++) begin
                    if (pending[(priority_lane+n)%4].size() > 0 && chosen == -1)
                        chosen = (priority_lane+n)%4;
                end
            end
            slot_valid = chosen >= 0;
            if (slot_valid) begin
                owner = chosen;
                expected = pending[chosen].pop_front();
                in_packet = !expected.last;
                if (expected.last) priority_lane = (chosen+1)%4;
            end
        end
        for (int i = 0; i < 4; i++) begin
            if (taken[i]) begin
                pending[i].push_back({s_last[i], s_keep[4*i+:4], s_data[32*i+:32]});
                accepted++;
            end
        end
    endtask

    initial begin
        if (!$value$plusargs("seed=%d", seed)) seed = 1;
        if ($test$plusargs("waves")) begin
            $dumpfile("axis_packet_mux.vcd");
            $dumpvars(0, tb_axis_packet_mux);
        end
        void'($urandom(seed));
        $display("axis_packet_mux seed=%0d", seed);
        for (int c = 0; c < 5200; c++) begin
            @(negedge clk);
            drive(c);
            #1;
            observe(c);
        end
        for (int i = 0; i < 4; i++) begin
            if (pending[i].size() != 0 || remaining[i] != 0 || packets[i] == 0 ||
                stalls[i] == 0 || partial[i] == 0 || retired[i] == 0)
                $fatal(1, "lane %0d drain or coverage failure", i);
            $display("lane=%0d beats=%0d packets=%0d stalled_cycles=%0d partial_last=%0d",
                     i, retired[i], packets[i], stalls[i], partial[i]);
        end
        if (slot_valid || s_valid != 0 || delivered+dropped != accepted ||
            dropped == 0 || gaps == 0 || contention == 0)
            $fatal(1, "accounting or coverage failure");
        $display("PASS axis_packet_mux seed=%0d delivered=%0d reset_flush=%0d gaps=%0d contention=%0d",
                 seed, delivered, dropped, gaps, contention);
        $finish;
    end
endmodule
