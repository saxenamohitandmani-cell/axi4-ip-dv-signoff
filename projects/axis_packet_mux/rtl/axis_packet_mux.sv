// Four 32-bit AXI4-Stream inputs, one output. Lane 0 occupies the low bits.
// Each lane has two slots so READY only depends on local registered state.
module axis_packet_mux (
    input  logic clk, rst_n,
    input  logic [3:0]   s_valid, s_last,
    input  logic [127:0] s_data,
    input  logic [15:0]  s_keep,
    output logic [3:0]   s_ready,
    output logic         m_valid, m_last,
    output logic [31:0]  m_data,
    output logic [3:0]   m_keep,
    output logic [1:0]   m_id,
    input  logic         m_ready
);
    logic [36:0] head [0:3];
    logic [3:0] nonempty, pop;
    logic [1:0] cursor, grant;
    logic locked, found;
    wire load = !m_valid || m_ready;

    // A multibeat packet owns the scheduler even when its source pauses.
    always_comb begin
        grant = cursor;
        found = nonempty[cursor];
        if (!locked) begin
            for (int step = 1; step < 4; step++) begin
                if (!found && nonempty[cursor + step[1:0]]) begin
                    grant = cursor + step[1:0];
                    found = 1'b1;
                end
            end
        end
        pop = '0;
        if (load && found) pop[grant] = 1'b1;
    end

    for (genvar i = 0; i < 4; i++) begin : lane
        logic [36:0] tail;
        logic [1:0] count;
        wire [36:0] beat = {s_last[i], s_keep[4*i+:4], s_data[32*i+:32]};
        assign s_ready[i] = rst_n && count != 2;
        assign nonempty[i] = count != 0;
        wire push = s_valid[i] && s_ready[i];

        always_ff @(posedge clk) begin
            if (!rst_n) count <= '0;
            else begin
                case ({push, pop[i]})
                    2'b10: begin
                        if (count == 0) head[i] <= beat;
                        else tail <= beat;
                        count <= count + 1'b1;
                    end
                    2'b01: begin
                        head[i] <= tail;
                        count <= count - 1'b1;
                    end
                    // READY is low at count=2, so push+pop implies count=1.
                    2'b11: head[i] <= beat;
                    default: ;
                endcase
            end
        end
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            cursor <= '0;
            locked <= 1'b0;
            m_valid <= 1'b0;
            m_id <= '0;
            {m_last, m_keep, m_data} <= '0;
        end else if (load) begin
            m_valid <= found;
            if (found) begin
                m_id <= grant;
                {m_last, m_keep, m_data} <= head[grant];
                locked <= !head[grant][36];
                cursor <= head[grant][36] ? grant + 2'd1 : grant;
            end
        end
    end

`ifdef VERILATOR
    assert property (@(posedge clk) disable iff (!rst_n)
        m_valid && !m_ready |=> m_valid && $stable({m_id,m_last,m_keep,m_data}));
    assert property (@(posedge clk) disable iff (!rst_n) $onehot0(pop));
`endif
endmodule
