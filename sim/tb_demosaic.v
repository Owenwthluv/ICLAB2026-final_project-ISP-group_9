//==============================================================================
// tb_demosaic.v  --  Unit test: demosaic.v vs. built-in MHC reference
//==============================================================================
`timescale 1ns/1ps
module tb_demosaic;

localparam CYC  = 5.0;
localparam MAXN = 1920*1080;
parameter  FULL_SIZE_TEST = 1;

reg         clk = 0, s_rst_n = 0;
reg  [10:0] img_w = 11'd64, img_h = 11'd64;
reg         in_valid = 0;
reg  [11:0] pixel = 0;
wire        out_valid;
wire [11:0] r_px, g_px, b_px;
wire [10:0] lb_ra, lb_wa;
wire [47:0] lb_q, lb_d;
wire        lb_wen;

always #(CYC/2) clk = ~clk;

// DUT
demosaic #(.MAX_W(1920)) dut (
    .clk(clk), .s_rst_n(s_rst_n),
    .img_w(img_w), .img_h(img_h),
    .in_valid(in_valid), .pixel(pixel),
    .out_valid(out_valid), .R_pixel(r_px), .G_pixel(g_px), .B_pixel(b_px),
    .lb_raddr(lb_ra), .lb_rdata(lb_q), .lb_waddr(lb_wa), .lb_wdata(lb_d), .lb_wen(lb_wen)
);

// Line buffer SRAM
sram_2p_model #(.DATA_W(48), .ADDR_W(11), .DEPTH(1920)) u_lb (
    .CLK(clk), .AA(lb_ra), .QA(lb_q), .WENB(lb_wen), .AB(lb_wa), .DB(lb_d)
);

reg [11:0] bay  [0:MAXN-1];
reg [35:0] gold [0:MAXN-1];
integer W, H, N;
integer seed = 12345;
integer errors = 0, total = 0, frames = 0, gaps = 0;
integer n_out, f_err;
reg     gap_en;

// Reference model
function integer mirror;
    input integer i, n;
    begin
        if (i < 0)       mirror = -i;
        else if (i >= n) mirror = 2*(n-1) - i;
        else             mirror = i;
    end
endfunction

function [11:0] clip12;
    input integer x;
    begin
        if (x < 0)         clip12 = 12'd0;
        else if (x > 4095) clip12 = 12'd4095;
        else               clip12 = x[11:0];
    end
endfunction

function integer p;
    input integer r, c;
    begin
        p = bay[mirror(r, H)*W + mirror(c, W)];
    end
endfunction

task build_gold;
    integer r, c, C, ns1, we1, ns2, we2, dg;
    integer k_g, k_row, k_col, k_diag;
    reg [11:0] v_g, v_row, v_col, v_diag;
    begin
        for (r = 0; r < H; r = r + 1)
            for (c = 0; c < W; c = c + 1) begin
                C   = p(r, c);
                ns1 = p(r-1, c) + p(r+1, c);
                we1 = p(r, c-1) + p(r, c+1);
                ns2 = p(r-2, c) + p(r+2, c);
                we2 = p(r, c-2) + p(r, c+2);
                dg  = p(r-1, c-1) + p(r-1, c+1) + p(r+1, c-1) + p(r+1, c+1);
                k_g    = 4*C + 2*(ns1 + we1) - (ns2 + we2);
                k_row  = 10*C + 8*we1 - 2*we2 - 2*dg + ns2;
                k_col  = 10*C + 8*ns1 - 2*ns2 - 2*dg + we2;
                k_diag = 12*C + 4*dg - 3*(ns2 + we2);
                v_g    = clip12((k_g    + 4) >>> 3);
                v_row  = clip12((k_row  + 8) >>> 4);
                v_col  = clip12((k_col  + 8) >>> 4);
                v_diag = clip12((k_diag + 8) >>> 4);
                case ({r[0], c[0]})
                    2'b00: gold[r*W+c] = {C[11:0], v_g, v_diag};
                    2'b01: gold[r*W+c] = {v_row, C[11:0], v_col};
                    2'b10: gold[r*W+c] = {v_col, C[11:0], v_row};
                    2'b11: gold[r*W+c] = {v_diag, v_g, C[11:0]};
                endcase
            end
    end
endtask

// Input patterns
task build_input;
    input integer mode;
    integer r, c, v;
    begin
        for (r = 0; r < H; r = r + 1)
            for (c = 0; c < W; c = c + 1) begin
                case (mode)
                    0: v = $random(seed) & 12'hfff;
                    1: v = 0;
                    2: v = 4095;
                    3: v = (((r >> 1) + (c >> 1)) & 1) ? 4095 : 0;
                    4: v = ({r[0], c[0]} == 2'b01 || {r[0], c[0]} == 2'b10) ? 4095 : 0;
                    5: v = (c * 4095) / (W - 1);
                    6: v = (($random(seed) & 3) == 0) ? 4095 : ($random(seed) & 12'h0ff);
                    default: v = $random(seed) & 12'hfff;
                endcase
                bay[r*W+c] = v[11:0];
            end
    end
endtask

// Output checker
always @(posedge clk) begin
    if (s_rst_n && out_valid) begin
        if (n_out >= N) begin
            errors = errors + 1;
            if (errors <= 10) $display("FAIL extra output in frame %0d", frames);
        end
        else if ({r_px, g_px, b_px} !== gold[n_out]) begin
            errors = errors + 1;
            f_err  = f_err + 1;
            if (errors <= 10)
                $display("FAIL frame %0d px (r%0d c%0d): got %h exp %h",
                         frames, n_out / W, n_out % W, {r_px, g_px, b_px}, gold[n_out]);
        end
        n_out = n_out + 1;
    end
end

// One frame
task run_frame;
    input integer w, h, mode, gap;
    integer i, wait_cyc;
    begin
        W = w; H = h; N = w * h;
        frames = frames + 1;
        build_input(mode);
        build_gold;
        n_out = 0; f_err = 0;
        @(negedge clk);
        s_rst_n = 0;
        img_w = w; img_h = h;
        repeat (3) @(negedge clk);
        s_rst_n = 1;
        repeat (5) @(negedge clk);
        for (i = 0; i < N; i = i + 1) begin
            while (gap && (($random(seed) & 3) == 0)) begin
                in_valid = 0;
                gaps = gaps + 1;
                @(negedge clk);
            end
            in_valid = 1;
            pixel    = bay[i];
            @(negedge clk);
        end
        in_valid = 0;
        wait_cyc = 0;
        while (n_out < N && wait_cyc < 4*w + 100) begin
            @(negedge clk);
            wait_cyc = wait_cyc + 1;
        end
        repeat (20) @(negedge clk);
        if (n_out != N) begin
            errors = errors + 1;
            $display("FAIL frame %0d: %0d outputs, expected %0d", frames, n_out, N);
        end
        total = total + N;
        $display("Frame %0d %0dx%0d mode=%0d gaps=%0d errors=%0d", frames, w, h, mode, gap, f_err);
    end
endtask

// Test sequence
initial begin
    run_frame(64, 64, 0, 0);
    run_frame(64, 64, 1, 1);
    run_frame(64, 64, 2, 0);
    run_frame(64, 64, 3, 1);
    run_frame(64, 64, 4, 0);
    run_frame(64, 64, 5, 1);
    run_frame(64, 64, 6, 0);
    run_frame(128, 128, 0, 1);
    run_frame(256, 256, 0, 0);
    run_frame(512, 512, 0, 1);
    run_frame(640, 480, 6, 0);
    if (FULL_SIZE_TEST) begin
        run_frame(1280, 720, 0, 1);
        run_frame(1920, 1080, 0, 1);
    end
    $display("Frames=%0d Pixels checked=%0d input gaps=%0d Errors=%0d", frames, total, gaps, errors);
    if (errors == 0) $display("ALL TESTS PASSED");
    else             $display("TEST FAILED");
    $finish;
end

initial begin
    #2000000000;
    $display("FAIL global timeout");
    $finish;
end

endmodule
