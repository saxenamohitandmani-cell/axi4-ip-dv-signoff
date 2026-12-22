// Optional bridge from a procedural bench to class-based verification.
// Requires a simulator supporting constrained randomization and covergroups.
class fault_item;
    rand bit [31:0] word;
    rand int unsigned faults, first, second;
    constraint legal {
        faults dist {0 := 1, 1 := 4, 2 := 4};
        first inside {[0:38]};
        second inside {[0:38]};
        faults == 2 -> first != second;
        solve faults before first, second;
    }
    function bit [38:0] mask();
        bit [38:0] m = '0;
        if (faults >= 1) m[first] = 1;
        if (faults == 2) m[second] = 1;
        return m;
    endfunction
endclass

module tb_classes;
    logic [31:0] data_i, data_o;
    logic [38:0] code_i, code_o;
    logic corrected_o, uncorrectable_o;
    secded dut (.*);
    mailbox #(fault_item) requests = new(4);
    localparam int COUNT = 1000;

    covergroup fault_cg with function sample(int unsigned n, int unsigned pos);
        option.per_instance = 1;
        errors: coverpoint n { bins clean = {0}; bins one = {1}; bins two = {2}; }
        location: coverpoint pos iff (n != 0) {
            bins payload = {[0:31]}; bins hamming = {[32:37]}; bins overall = {38};
        }
        kind_by_position: cross errors, location {
            ignore_bins no_fault = binsof(errors.clean);
        }
    endgroup
    fault_cg coverage_model = new();

    task automatic generate_requests();
        fault_item item;
        repeat (COUNT) begin
            item = new();
            if (!item.randomize()) $fatal(1, "Unsatisfiable stimulus");
            requests.put(item);
        end
    endtask

    task automatic drive_and_check();
        fault_item item;
        repeat (COUNT) begin
            requests.get(item);
            data_i = item.word;
            #1;
            code_i = code_o ^ item.mask();
            #1;
            if (corrected_o !== (item.faults == 1) ||
                uncorrectable_o !== (item.faults == 2) ||
                (item.faults < 2 && data_o !== item.word))
                $fatal(1, "data=%h mask=%h got=%h", item.word, item.mask(), data_o);
            coverage_model.sample(item.faults, item.first);
        end
    endtask

    initial begin
        fork
            generate_requests();
            drive_and_check();
        join
        $display("PASS classes transactions=%0d coverage=%0.2f%%",
                 COUNT, coverage_model.get_inst_coverage());
        $finish;
    end
endmodule
