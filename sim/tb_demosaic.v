//==============================================================================
// tb_demosaic.v  --  Unit test: demosaic.v vs. Python golden (bit exact)
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
//   python3 gen_pattern.py --w 64 --h 48 --out pat
//   iverilog -g2005 -DW=64 -DH=48 -o tb_dm tb_demosaic.v ../hdl/demosaic.v sram_2p_model.v && vvp tb_dm
// Define GAPS to insert random idle cycles into the input stream.
//==============================================================================
`timescale 1ns/1ps
`ifndef W
  `define W 64
`endif
`ifndef H
  `define H 64
`endif
`ifndef PAT
  `define PAT "pat"
`endif

module tb_demosaic;

localparam W = `W, H = `H, N = W*H;
localparam CYC = 5.0;

reg         clk = 0, s_rst_n = 0;
reg         in_valid = 0;
reg  [11:0] pixel = 0;
wire        out_valid;
wire [11:0] r_px, g_px, b_px;
wire [35:0] rgb = {r_px, g_px, b_px};   // packed only to compare with golden_dm.hex
wire [10:0] lb_ra, lb_wa;
wire [47:0] lb_q;
wire [11:0] lb_d;
wire [3:0]  lb_wen;

always #(CYC/2) clk = ~clk;

demosaic #(.MAX_W(1920)) dut (
    .clk(clk), .s_rst_n(s_rst_n),
    .img_w(W[10:0]), .img_h(H[10:0]),
    .in_valid(in_valid), .pixel(pixel),
    .out_valid(out_valid), .R_pixel(r_px), .G_pixel(g_px), .B_pixel(b_px),
    .lb_raddr(lb_ra), .lb_rdata(lb_q), .lb_waddr(lb_wa), .lb_wdata(lb_d), .lb_wen(lb_wen)
);

// off-chip line buffer SRAM
sram_2p_model #(.LANE_W(12), .LANES(4), .ADDR_W(11), .DEPTH(1920)) u_lb (
    .CLK(clk), .AA(lb_ra), .QA(lb_q), .WENB(lb_wen), .AB(lb_wa), .DB(lb_d)
);

reg [11:0] in_mem  [0:N-1];
reg [35:0] gold    [0:N-1];
integer i, n_out, n_err, seed;

initial begin
    $readmemh({`PAT, "/in_bayer.hex"},  in_mem);
    $readmemh({`PAT, "/golden_dm.hex"}, gold);
    seed = 7;
    repeat (3) @(posedge clk);
    s_rst_n <= 1;               // reset = start of frame
    repeat (5) @(posedge clk);  // idle cycles before the first pixel are fine
    for (i = 0; i < N; i = i + 1) begin
`ifdef GAPS
        while (($random(seed) & 3) == 0) begin
            in_valid <= 0;
            @(posedge clk);
        end
`endif
        in_valid <= 1;
        pixel    <= in_mem[i];
        @(posedge clk);
    end
    in_valid <= 0;
end

initial begin
    n_out = 0; n_err = 0;
    forever begin
        @(posedge clk);
        if (out_valid) begin
            if (rgb !== gold[n_out]) begin
                n_err = n_err + 1;
                if (n_err <= 10)
                    $display("MISMATCH px %0d (r%0d c%0d): got %h exp %h",
                             n_out, n_out / W, n_out % W, rgb, gold[n_out]);
            end
            n_out = n_out + 1;
        end
        if (n_out == N) begin
            repeat (20) @(posedge clk);   // make sure no extra output follows
            if (out_valid) n_out = n_out + 1;
            if (n_out != N) $display("ERROR: %0d outputs, expected %0d", n_out, N);
            if (n_err == 0 && n_out == N) $display("PASS: demosaic %0dx%0d, %0d pixels bit exact", W, H, N);
            else                          $display("FAIL: %0d mismatches", n_err);
            $finish;
        end
    end
end

initial begin
    #(CYC * (N * 3 + 10000));
    $display("TIMEOUT (outputs so far: %0d)", n_out);
    $finish;
end

endmodule
