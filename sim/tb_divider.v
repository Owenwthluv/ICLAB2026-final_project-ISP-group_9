`timescale 1ns/1ps
module tb_divider;
    reg clk, rst_n;
    reg div_r, div_b;
    reg [32:0] acc_r, acc_g, acc_b;
    reg [15:0] r_gain, b_gain;
    wire div_done;
    wire [15:0] r_gain_cal, b_gain_cal;
    integer pass_cnt, fail_cnt, i, seed;
    reg [32:0] rand_r, rand_g, rand_b;

    divider dut (
        .clk(clk), .rst_n(rst_n),
        .div_r(div_r), .div_b(div_b),
        .acc_r(acc_r), .acc_g(acc_g), .acc_b(acc_b),
        .r_gain(r_gain), .b_gain(b_gain),
        .div_done(div_done),
        .r_gain_cal(r_gain_cal), .b_gain_cal(b_gain_cal)
    );

    initial clk = 0;
    always #2.5 clk = ~clk; // 200 MHz

    function [15:0] golden_gain;
        input [32:0] g_sum, c_sum;
        input [15:0] old_gain;
        reg [44:0] q;
        begin
            if (c_sum == 0)
                golden_gain = old_gain;
            else begin
                q = {g_sum, 12'b0} / c_sum;
                golden_gain = (|q[44:16]) ? 16'hffff : q[15:0];
            end
        end
    endfunction

    // Called at a falling edge, with operands and channel already set.
    // Count rising edges from request through assertion of div_done.
    task wait_done;
        input integer expected_cycles;
        output integer cycles;
        begin
            cycles = 0;
            while (div_done !== 1'b1 && cycles < 60) begin
                @(posedge clk); #0.1;
                cycles = cycles + 1;
            end
            if (div_done !== 1'b1) begin
                $display("FAIL: divider timeout");
                $finish;
            end
            if (cycles != expected_cycles) begin
                $display("FAIL: latency expected=%0d actual=%0d", expected_cycles, cycles);
                fail_cnt = fail_cnt + 1;
            end
        end
    endtask

    task run_case;
        input [8*40-1:0] name;
        input [32:0] g_sum, r_sum, b_sum;
        reg [15:0] exp_r, exp_b, prev_b_cal;
        integer r_cycles, b_cycles;
        begin
            @(negedge clk);
            acc_g = g_sum; acc_r = r_sum; acc_b = b_sum;
            exp_r = golden_gain(g_sum, r_sum, r_gain);
            exp_b = golden_gain(g_sum, b_sum, b_gain);
            prev_b_cal = b_gain_cal;
            div_r = 1; div_b = 0;
            wait_done((r_sum == 0) ? 1 : 47, r_cycles);

            // Gain register captures on the edge leaving DIV_DONE.
            @(posedge clk); #0.1;
            if (r_gain_cal !== exp_r || b_gain_cal !== prev_b_cal || div_done !== 0) begin
                $display("FAIL %0s R: expected=%h actual=%h", name, exp_r, r_gain_cal);
                fail_cnt = fail_cnt + 1;
            end else pass_cnt = pass_cnt + 1;

            // Same cycle transition as AWB DIV_R -> DIV_B.
            @(negedge clk);
            div_r = 0; div_b = 1;
            wait_done((b_sum == 0) ? 1 : 47, b_cycles);
            @(posedge clk); #0.1;
            if (b_gain_cal !== exp_b || r_gain_cal !== exp_r || div_done !== 0) begin
                $display("FAIL %0s B: expected=%h actual=%h", name, exp_b, b_gain_cal);
                fail_cnt = fail_cnt + 1;
            end else pass_cnt = pass_cnt + 1;

            @(negedge clk);
            div_r = 0; div_b = 0;
            // Emulate AWB GAIN_UPDATE after both divisions.
            r_gain = r_gain_cal; b_gain = b_gain_cal;
            $display("%0s G=%0d R=%0d B=%0d | R=%h (exp %h) B=%h (exp %h) | cycles R=%0d B=%0d",
                     name, g_sum, r_sum, b_sum, r_gain_cal, exp_r, b_gain_cal, exp_b, r_cycles, b_cycles);
        end
    endtask

    initial begin
        rst_n = 0; div_r = 0; div_b = 0;
        acc_r = 0; acc_g = 0; acc_b = 0;
        r_gain = 16'h1000; b_gain = 16'h1000;
        pass_cnt = 0; fail_cnt = 0; seed = 12345;
        repeat (3) @(negedge clk);
        if (r_gain_cal !== 16'h1000 || b_gain_cal !== 16'h1000 || div_done !== 0) begin
            $display("FAIL: reset"); fail_cnt = fail_cnt + 1;
        end
        rst_n = 1;
        run_case("Unity",             4000, 4000, 4000);
        run_case("Gain greater than 1",5000, 4000, 2000);
        run_case("Gain less than 1",   2000, 4000, 8000);
        run_case("Truncation",         1000, 3000, 6000);
        run_case("Zero dividend",      0,    4000, 2000);
        run_case("Distinct prior gains",5000,4000, 2000);
        run_case("R divide by zero",   4000, 0,    2000);
        run_case("B divide by zero",   4000, 2000, 0);
        run_case("Both divide by zero",0,    0,    0);
        run_case("Overflow",           20000,1000, 500);
        run_case("Saturation boundary",65535,4096, 4095);
        run_case("Exact overflow",     65536,4096, 4096);
        run_case("Max accumulators",   33'h1ffffffff,33'h1ffffffff,33'h1ffffffff);
        run_case("Max numerator",      33'h1ffffffff,33'd1,33'd2);
        run_case("Max denominator",    33'd1,33'h1ffffffff,33'h100000000);
        for (i=0; i<100; i=i+1) begin
            rand_g = {$random(seed), $random(seed)};
            rand_r = {$random(seed), $random(seed)};
            rand_b = {$random(seed), $random(seed)};
            run_case("Random", rand_g, rand_r, rand_b);
        end
        $display("========================================");
        $display("Channel checks passed: %0d, failures: %0d", pass_cnt, fail_cnt);
        if (fail_cnt == 0) $display("ALL TESTS PASSED");
        else $display("TEST FAILED");
        $finish;
    end

    initial begin
        #1000000;
        $display("FAIL: global timeout");
        $finish;
    end
endmodule
