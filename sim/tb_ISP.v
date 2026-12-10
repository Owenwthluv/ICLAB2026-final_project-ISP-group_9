//==============================================================================
// tb_ISP.v  --  Integration test: ISP top + behavioral Input/Output SRAM
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
// Flow: reset -> write config registers (valid/ready) -> enable pulse
//       -> wait for done -> compare Output SRAM with golden_isp.hex
//   python3 gen_pattern.py --w 64 --h 64 --out pat
//   iverilog -g2005 -DWC=0 -DHC=0 -o tb_isp tb_ISP.v sram_model.v sram_2p_model.v ../hdl/*.v && vvp tb_isp
// WC/HC = 3-bit size codes (see hdl/img_size_dec.v), W/H = matching pixels.
// FRAMES = number of back-to-back frames (default 2).
// Define DUMP to write a VCD waveform (use fsdb with VCS/Verdi in the lab).
//==============================================================================
`timescale 1ns/1ps
`ifndef WC
  `define WC 0
`endif
`ifndef HC
  `define HC 0
`endif
`ifndef W
  `define W 64
`endif
`ifndef H
  `define H 64
`endif
`ifndef PAT
  `define PAT "pat"
`endif
`ifndef FRAMES
  `define FRAMES 2
`endif

module tb_ISP;

localparam W = `W, H = `H, N = W*H;
localparam CYC = 5.0;                 // 200 MHz

reg         clk = 0, s_rst_n = 0;
reg         enable = 0;
reg  [2:0]  img_width = 0, img_height = 0;
reg         cfg_valid = 0;
reg  [9:0]  cfg_addr  = 0;
reg  [31:0] cfg_wdata = 0;
wire        busy, done, cfg_ready;
wire [11:0] sram_in_data;
wire [23:0] sram_out_wdata;
wire [20:0] sram_in_addr, sram_out_addr;
wire        sram_out_wen;
wire [10:0] lb0_ra, lb0_wa, lb1_ra, lb1_wa;
wire [47:0] lb0_q, lb1_q;
wire [11:0] lb0_d, lb1_d;
wire [3:0]  lb0_wen, lb1_wen;

always #(CYC/2) clk = ~clk;

ISP dut (
    .clk(clk), .s_rst_n(s_rst_n),
    .enable(enable), .busy(busy), .done(done),
    .img_width(img_width), .img_height(img_height),
    .sram_in_data(sram_in_data), .sram_out_wdata(sram_out_wdata),
    .sram_in_addr(sram_in_addr), .sram_out_addr(sram_out_addr), .sram_out_wen(sram_out_wen),
    .sram_lb0_raddr(lb0_ra), .sram_lb0_rdata(lb0_q), .sram_lb0_waddr(lb0_wa),
    .sram_lb0_wdata(lb0_d),  .sram_lb0_wen(lb0_wen),
    .sram_lb1_raddr(lb1_ra), .sram_lb1_rdata(lb1_q), .sram_lb1_waddr(lb1_wa),
    .sram_lb1_wdata(lb1_d),  .sram_lb1_wen(lb1_wen),
    .cfg_valid(cfg_valid), .cfg_ready(cfg_ready), .cfg_addr(cfg_addr), .cfg_wdata(cfg_wdata)
);

// Input SRAM: read only (CEN tied low, WEN tied high)
sram_model #(.DATA_W(12), .ADDR_W(21), .DEPTH(N)) u_in_sram (
    .CLK(clk), .CEN(1'b0), .WEN(1'b1), .A(sram_in_addr), .D(12'd0), .Q(sram_in_data)
);

// Off-chip line buffer SRAMs (two-port), one per window stage
sram_2p_model #(.LANE_W(12), .LANES(4), .ADDR_W(11), .DEPTH(1920)) u_lb0_sram (
    .CLK(clk), .AA(lb0_ra), .QA(lb0_q), .WENB(lb0_wen), .AB(lb0_wa), .DB(lb0_d)
);
sram_2p_model #(.LANE_W(12), .LANES(4), .ADDR_W(11), .DEPTH(1920)) u_lb1_sram (
    .CLK(clk), .AA(lb1_ra), .QA(lb1_q), .WENB(lb1_wen), .AB(lb1_wa), .DB(lb1_d)
);

// Output SRAM: write only
sram_model #(.DATA_W(24), .ADDR_W(21), .DEPTH(N)) u_out_sram (
    .CLK(clk), .CEN(sram_out_wen), .WEN(sram_out_wen), .A(sram_out_addr), .D(sram_out_wdata), .Q()
);

reg [23:0] gold [0:N-1];
integer i, f, n_err, t_start, t_end;

// one configuration write with valid/ready handshake
task cfg_write;
    input [9:0]  addr;
    input [31:0] data;
    begin
        cfg_valid <= 1; cfg_addr <= addr; cfg_wdata <= data;
        @(posedge clk);
        while (!cfg_ready) @(posedge clk);
        cfg_valid <= 0;
    end
endtask

initial begin
`ifdef DUMP
    $dumpfile("tb_ISP.vcd");
    $dumpvars(0, tb_ISP);
`endif
    $readmemh({`PAT, "/in_bayer.hex"}, u_in_sram.mem);   // load input image
    $readmemh({`PAT, "/golden_isp.hex"}, gold);

    repeat (3) @(posedge clk);
    s_rst_n <= 1;
    @(posedge clk);

    // configuration (values are ignored by the current stubs)
    cfg_write(10'h000, 32'd0);        // BLC R
    cfg_write(10'h001, 32'd0);        // BLC Gr
    cfg_write(10'h002, 32'd0);        // BLC Gb
    cfg_write(10'h003, 32'd0);        // BLC B
    cfg_write(10'h040, 32'd1);        // AWB auto

    for (f = 0; f < `FRAMES; f = f + 1) begin
        for (i = 0; i < N; i = i + 1) u_out_sram.mem[i] = 24'hxxxxxx;   // clear output SRAM
        // start
        enable <= 1; img_width <= `WC; img_height <= `HC;
        @(posedge clk);
        enable <= 0;
        t_start = $time;

        @(posedge clk);
        while (!done) @(posedge clk);
        t_end = $time;

        // compare
        n_err = 0;
        for (i = 0; i < N; i = i + 1) begin
            if (u_out_sram.mem[i] !== gold[i]) begin
                n_err = n_err + 1;
                if (n_err <= 10)
                    $display("MISMATCH px %0d (r%0d c%0d): got %h exp %h",
                             i, i / W, i % W, u_out_sram.mem[i], gold[i]);
            end
        end
        $display("Frame %0d, %0dx%0d: %0d cycles from enable to done (%0d pixels, overhead %0d cycles)",
                 f, W, H, (t_end - t_start) / CYC, N, (t_end - t_start) / CYC - N);
        if (n_err == 0) $display("PASS: ISP output matches golden_isp.hex");
        else            $display("FAIL: %0d mismatches", n_err);
    end
    $writememh("out_rgb.hex", u_out_sram.mem, 0, N-1);   // dump output image
    $finish;
end

initial begin
    #(CYC * (N * 2 + 20000) * `FRAMES);
    $display("TIMEOUT");
    $finish;
end

endmodule
