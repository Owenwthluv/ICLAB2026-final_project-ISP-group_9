`timescale 1ns/1ps
module tb_Gamma;
    reg clk = 0;
    always #2.5 clk = ~clk;
    reg rst_n = 0, in_valid = 0, in_sof = 0, out_ready = 0;
    reg [11:0] r_in = 0, g_in = 0, b_in = 0;
    wire in_ready, out_valid, out_sof;
    wire [7:0] r_out, g_out, b_out;
    Gamma dut (.clk(clk), .rst_n(rst_n), .in_valid(in_valid),
        .in_ready(in_ready), .in_sof(in_sof), .r_in(r_in),
        .g_in(g_in), .b_in(b_in), .out_valid(out_valid),
        .out_ready(out_ready), .out_sof(out_sof),
        .r_out(r_out), .g_out(g_out), .b_out(b_out));

    // Independent sRGB endpoints, rounded to UQ8.4 in Python.
    reg [11:0] endpoint [0:64];
    initial begin
        endpoint[0] = 12'd0;
        endpoint[1] = 12'd537;
        endpoint[2] = 12'd791;
        endpoint[3] = 12'd978;
        endpoint[4] = 12'd1132;
        endpoint[5] = 12'd1264;
        endpoint[6] = 12'd1381;
        endpoint[7] = 12'd1488;
        endpoint[8] = 12'd1586;
        endpoint[9] = 12'd1677;
        endpoint[10] = 12'd1762;
        endpoint[11] = 12'd1842;
        endpoint[12] = 12'd1919;
        endpoint[13] = 12'd1991;
        endpoint[14] = 12'd2061;
        endpoint[15] = 12'd2128;
        endpoint[16] = 12'd2192;
        endpoint[17] = 12'd2253;
        endpoint[18] = 12'd2313;
        endpoint[19] = 12'd2371;
        endpoint[20] = 12'd2427;
        endpoint[21] = 12'd2481;
        endpoint[22] = 12'd2534;
        endpoint[23] = 12'd2586;
        endpoint[24] = 12'd2636;
        endpoint[25] = 12'd2685;
        endpoint[26] = 12'd2733;
        endpoint[27] = 12'd2780;
        endpoint[28] = 12'd2826;
        endpoint[29] = 12'd2871;
        endpoint[30] = 12'd2915;
        endpoint[31] = 12'd2958;
        endpoint[32] = 12'd3001;
        endpoint[33] = 12'd3042;
        endpoint[34] = 12'd3083;
        endpoint[35] = 12'd3123;
        endpoint[36] = 12'd3163;
        endpoint[37] = 12'd3202;
        endpoint[38] = 12'd3240;
        endpoint[39] = 12'd3278;
        endpoint[40] = 12'd3315;
        endpoint[41] = 12'd3351;
        endpoint[42] = 12'd3387;
        endpoint[43] = 12'd3423;
        endpoint[44] = 12'd3458;
        endpoint[45] = 12'd3493;
        endpoint[46] = 12'd3527;
        endpoint[47] = 12'd3561;
        endpoint[48] = 12'd3594;
        endpoint[49] = 12'd3627;
        endpoint[50] = 12'd3660;
        endpoint[51] = 12'd3692;
        endpoint[52] = 12'd3724;
        endpoint[53] = 12'd3755;
        endpoint[54] = 12'd3786;
        endpoint[55] = 12'd3817;
        endpoint[56] = 12'd3847;
        endpoint[57] = 12'd3878;
        endpoint[58] = 12'd3907;
        endpoint[59] = 12'd3937;
        endpoint[60] = 12'd3966;
        endpoint[61] = 12'd3995;
        endpoint[62] = 12'd4024;
        endpoint[63] = 12'd4052;
        endpoint[64] = 12'd4080;
    end

    function [7:0] golden;
        input [11:0] x;
        integer idx, frac, value;
        begin
            idx = x / 64;
            frac = x % 64;
            value = endpoint[idx] * (64-frac) + endpoint[idx+1] * frac;
            golden = (value + 512) / 1024;
        end
    endfunction

    reg [24:0] expected [0:32767];
    integer wr = 0, rd = 0, errors = 0, stalls = 0;
    integer bubbles = 0, i, j, seed = 12345;
    reg [2:0] model_valid = 0;
    reg held = 0;
    reg [24:0] held_data;
    wire [24:0] actual = {out_sof,r_out,g_out,b_out};
    always @(posedge clk) begin
        if (!rst_n) begin
            model_valid = 0;
            held = 0;
            wr = 0;
            rd = 0;
            #0.001;
            if ({out_valid,actual} !== 26'd0) begin
                errors = errors + 1;
                $display("ERROR reset output");
            end
        end else begin
            if (out_valid !== model_valid[2] ||
                in_ready !== (!model_valid[2] || out_ready)) begin
                errors = errors + 1;
                $display("ERROR pipeline control at %t", $time);
            end
            if (held && (out_valid !== 1'b1 || actual !== held_data)) begin
                errors = errors + 1;
                $display("ERROR stalled output changed at %t", $time);
            end
            if (out_valid && out_ready) begin
                if (rd >= wr) begin
                    errors = errors + 1;
                    $display("ERROR unexpected output at %t", $time);
                end else if (actual !== expected[rd]) begin
                    errors = errors + 1;
                    $display("ERROR pixel %0d expected=%h actual=%h", rd, expected[rd], actual);
                end
                rd = rd + 1;
            end
            if (in_valid && in_ready) begin
                expected[wr] = {in_sof,golden(r_in),golden(g_in),golden(b_in)};
                wr = wr + 1;
            end
            if (!in_valid && in_ready) bubbles = bubbles + 1;
            held = out_valid && !out_ready;
            held_data = actual;
            if (held) stalls = stalls + 1;
            if (!model_valid[2] || out_ready)
                model_valid = {model_valid[1:0],in_valid && in_ready};
        end
    end

    // Drive on falling edges; hold input stable until accepted.
    task send_pixel;
        input [11:0] r,g,b;
        input sof, random_flow;
        integer n;
        begin
            @(negedge clk);
            if (random_flow) begin
                n = $random(seed) & 3;
                if (n == 0) begin
                    in_valid = 0;
                    in_sof = 0;
                    out_ready = ($random(seed) & 3) != 0;
                    @(negedge clk);
                end
            end
            r_in = r; g_in = g; b_in = b;
            in_valid = 1; in_sof = sof;
            out_ready = !random_flow || (($random(seed) & 3) != 0);
            @(posedge clk);
            while (!in_ready) begin
                @(negedge clk);
                out_ready = !random_flow || (($random(seed) & 3) != 0);
                @(posedge clk);
            end
        end
    endtask

    task drain;
        begin
            @(negedge clk);
            in_valid = 0; in_sof = 0; out_ready = 1;
            repeat (5) @(negedge clk);
            if (rd != wr || out_valid !== 1'b0) begin
                errors = errors + 1;
                $display("ERROR drain sent=%0d checked=%0d",wr,rd);
            end
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        rst_n = 1;
        $display("TEST black and white");
        send_pixel(0,0,0,1,0);
        send_pixel(4095,4095,4095,0,0);
        drain;
        $display("TEST exhaustive RGB (4096 values per channel)");
        for (i=0;i<4096;i=i+1)
            send_pixel(i,4095-i,(i*17+123)&4095,i==0,0);
        drain;
        $display("TEST LUT boundaries");
        for (i=1;i<64;i=i+1) begin
            j=i*64;
            send_pixel(j-1,j,j+1,i==1,1);
            send_pixel(j,j+1,j-1,0,1);
            send_pixel(j+1,j-1,j,0,1);
        end
        drain;
        $display("TEST random RGB, bubbles, backpressure and SOF");
        for (i=0;i<10000;i=i+1)
            send_pixel($random(seed),$random(seed),$random(seed),i%256==0,1);
        drain;
        if (wr != 14287 || rd != 14287 || stalls == 0 || bubbles == 0) begin
            errors = errors + 1;
            $display("ERROR coverage/count");
        end
        $display("Pixels sent=%0d checked=%0d stalls=%0d bubbles=%0d errors=%0d",wr,rd,stalls,bubbles,errors);
        if (errors == 0) $display("ALL TESTS PASSED");
        else $display("TEST FAILED: %0d errors",errors);
        $finish;
    end
    initial begin
        #2000000;
        $display("TEST FAILED: timeout");
        $finish;
    end
endmodule
