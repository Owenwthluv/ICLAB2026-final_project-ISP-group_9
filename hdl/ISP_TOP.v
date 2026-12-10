//==============================================================================
// ISP top
//==============================================================================
module ISP (
    // system
    input             clk,
    input             s_rst_n,

    // control
    input             enable,
    output            busy,
    output reg        done,

    // image size
    input      [2:0]  img_width,
    input      [2:0]  img_height,

    // data
    input      [11:0] sram_in_data,
    output     [23:0] sram_out_wdata,

    // SRAM control
    output     [20:0] sram_in_addr,
    output     [20:0] sram_out_addr,
    output            sram_out_wen,

    // line buffer SRAM: bilateral
    output     [10:0] sram_lb0_raddr,
    input      [47:0] sram_lb0_rdata,
    output     [10:0] sram_lb0_waddr,
    output     [47:0] sram_lb0_wdata,
    output            sram_lb0_wen,
    // line buffer SRAM: demosaic
    output     [10:0] sram_lb1_raddr,
    input      [47:0] sram_lb1_rdata,
    output     [10:0] sram_lb1_waddr,
    output     [47:0] sram_lb1_wdata,
    output            sram_lb1_wen,

    // configuration
    input             cfg_valid,
    output            cfg_ready,
    input      [9:0]  cfg_addr,
    input      [31:0] cfg_wdata
);

//------------------------------------------------------------------------------
// Top FSM
//------------------------------------------------------------------------------
localparam IDLE = 2'd0, INIT = 2'd1, RUN = 2'd2, DONE = 2'd3;

reg [1:0] state, nxt_state;

reg  [10:0] img_w, img_h;
reg  [20:0] total_px;
wire [10:0] dec_w, dec_h;

reg  [20:0] rd_cnt;
reg  [20:0] wr_cnt;

wire        out_valid;
wire [23:0] out_rgb;
wire        last_done;
wire        wr_last = last_done;
wire        idle    = (state == IDLE) | (state == DONE);

always @(*) begin
    case (state)
        IDLE:    nxt_state = enable  ? INIT : IDLE;
        INIT:    nxt_state = RUN;
        RUN:     nxt_state = wr_last ? DONE : RUN;
        default: nxt_state = enable  ? INIT : IDLE;
    endcase
end

always @(posedge clk) begin
    if (!s_rst_n) state <= IDLE;
    else          state <= nxt_state;
end

img_size_dec u_size (
    .w_code (img_width),
    .h_code (img_height),
    .width  (dec_w),
    .height (dec_h)
);

always @(posedge clk) begin
    if (!s_rst_n) begin
        img_w    <= 11'd0;
        img_h    <= 11'd0;
        total_px <= 21'd0;
    end
    else begin
        if (idle && enable) begin
            img_w <= dec_w;
            img_h <= dec_h;
        end
        if (state == INIT) total_px <= img_w * img_h;
    end
end

assign busy      = ~idle;
assign cfg_ready = idle;

wire frame_init = (state == INIT);

// Per-frame core reset
reg core_rst_n;
always @(posedge clk) begin
    if (!s_rst_n) core_rst_n <= 1'b0;
    else          core_rst_n <= (nxt_state != INIT);
end

always @(posedge clk) begin
    if (!s_rst_n) done <= 1'b0;
    else          done <= wr_last;
end

//------------------------------------------------------------------------------
// Configuration registers
//------------------------------------------------------------------------------
wire [47:0]  blc_black;
wire [15:0]  blc_gain;
wire         awb_auto;
wire [47:0]  awb_gain;
wire [11:0]  awb_th_low, awb_th_high;
wire [143:0] ccm_coef;

cfg_regs u_cfg (
    .clk        (clk),
    .s_rst_n    (s_rst_n),
    .cfg_valid  (cfg_valid),
    .cfg_ready  (cfg_ready),
    .cfg_addr   (cfg_addr),
    .cfg_wdata  (cfg_wdata),
    .blc_black  (blc_black),
    .blc_gain   (blc_gain),
    .awb_auto   (awb_auto),
    .awb_gain   (awb_gain),
    .awb_th_low (awb_th_low),
    .awb_th_high(awb_th_high),
    .ccm_coef   (ccm_coef)
);

//------------------------------------------------------------------------------
// Read controller
//------------------------------------------------------------------------------
wire rd_en = (state == RUN) && (rd_cnt < total_px);
reg  rd_valid;

always @(posedge clk) begin
    if (!s_rst_n) begin
        rd_cnt   <= 21'd0;
        rd_valid <= 1'b0;
    end
    else begin
        rd_valid <= rd_en;
        if (frame_init) rd_cnt <= 21'd0;
        else if (rd_en)  rd_cnt <= rd_cnt + 21'd1;
    end
end

assign sram_in_addr = rd_en ? rd_cnt : 21'd0;

//------------------------------------------------------------------------------
// Streaming ISP core
//------------------------------------------------------------------------------
wire        blc_valid, bf_valid, dm_valid, awb_valid, ccm_valid;
wire [11:0] blc_data,  bf_data;
wire [11:0] dm_r,  dm_g,  dm_b;
wire [11:0] awb_r, awb_g, awb_b;
wire [11:0] ccm_r, ccm_g, ccm_b;
wire [7:0]  gm_r,  gm_g,  gm_b;

// BLC
blc u_blc (
    .clk         (clk),        .s_rst_n   (core_rst_n),
    .img_w       (img_w),      .img_h     (img_h),
    .cfg_black   (blc_black),  .cfg_gain  (blc_gain),
    .in_valid    (rd_valid),   .in_data   (sram_in_data),
    .out_valid   (blc_valid),  .out_data  (blc_data)
);

// Bilateral filter
bilateral u_bf (
    .clk         (clk),        .s_rst_n   (core_rst_n),
    .img_w       (img_w),      .img_h     (img_h),
    .in_valid    (blc_valid),  .in_data   (blc_data),
    .out_valid   (bf_valid),   .out_data  (bf_data),
    .lb_raddr    (sram_lb0_raddr), .lb_rdata (sram_lb0_rdata),
    .lb_waddr    (sram_lb0_waddr), .lb_wdata (sram_lb0_wdata),
    .lb_wen      (sram_lb0_wen)
);

// Demosaic
demosaic #(.MAX_W(1920)) u_dm (
    .clk         (clk),        .s_rst_n   (core_rst_n),
    .img_w       (img_w),      .img_h     (img_h),
    .in_valid    (bf_valid),   .pixel     (bf_data),
    .out_valid   (dm_valid),
    .R_pixel     (dm_r),       .G_pixel   (dm_g),       .B_pixel   (dm_b),
    .lb_raddr    (sram_lb1_raddr), .lb_rdata (sram_lb1_rdata),
    .lb_waddr    (sram_lb1_waddr), .lb_wdata (sram_lb1_wdata),
    .lb_wen      (sram_lb1_wen)
);

// AWB start of frame
reg dm_first;
always @(posedge clk) begin
    if (!core_rst_n)    dm_first <= 1'b1;
    else if (dm_valid)  dm_first <= 1'b0;
end
wire dm_sof = dm_valid & dm_first;

// AWB size code
reg [2:0] awb_size;
always @(*) begin
    case ({img_w, img_h})
        {11'd256,  11'd256 }: awb_size = 3'd0;
        {11'd512,  11'd512 }: awb_size = 3'd1;
        {11'd640,  11'd480 }: awb_size = 3'd2;
        {11'd1280, 11'd720 }: awb_size = 3'd3;
        {11'd1920, 11'd1080}: awb_size = 3'd4;
        default:              awb_size = 3'd7;
    endcase
end

// AWB
AWB u_awb (
    .clk         (clk),        .rst_n     (s_rst_n),
    .r_in        (dm_r),       .g_in      (dm_g),       .b_in      (dm_b),
    .in_valid    (dm_valid),   .in_ready  (),
    .in_sof      (dm_sof),     .img_size  (awb_size),
    .r_out       (awb_r),      .g_out     (awb_g),      .b_out     (awb_b),
    .out_valid   (awb_valid),  .out_ready (1'b1),       .out_sof   ()
);

// CCM
CCM u_ccm (
    .clk         (clk),        .rst_n     (core_rst_n),
    .in_valid    (awb_valid),  .in_ready  (),           .in_sof    (1'b0),
    .r_in        (awb_r),      .g_in      (awb_g),      .b_in      (awb_b),
    .out_valid   (ccm_valid),  .out_ready (1'b1),       .out_sof   (),
    .r_out       (ccm_r),      .g_out     (ccm_g),      .b_out     (ccm_b),
    .c00 (ccm_coef[ 15:  0]),  .c01 (ccm_coef[ 31: 16]),  .c02 (ccm_coef[ 47: 32]),
    .c10 (ccm_coef[ 63: 48]),  .c11 (ccm_coef[ 79: 64]),  .c12 (ccm_coef[ 95: 80]),
    .c20 (ccm_coef[111: 96]),  .c21 (ccm_coef[127:112]),  .c22 (ccm_coef[143:128])
);

// Gamma
GAMMA u_gamma (
    .clk         (clk),        .rst_n     (core_rst_n),
    .in_valid    (ccm_valid),  .in_ready  (),           .in_sof    (1'b0),
    .r_in        (ccm_r),      .g_in      (ccm_g),      .b_in      (ccm_b),
    .out_valid   (out_valid),  .out_ready (1'b1),       .out_sof   (),
    .r_out       (gm_r),       .g_out     (gm_g),       .b_out     (gm_b)
);

assign out_rgb = {gm_r, gm_g, gm_b};

// Frame done
assign last_done = out_valid & (wr_cnt == total_px - 21'd1);

//------------------------------------------------------------------------------
// Write controller
//------------------------------------------------------------------------------
always @(posedge clk) begin
    if (!s_rst_n)          wr_cnt <= 21'd0;
    else if (frame_init)  wr_cnt <= 21'd0;
    else if (out_valid)    wr_cnt <= wr_cnt + 21'd1;
end

assign sram_out_addr  = wr_cnt;
assign sram_out_wdata = out_rgb;
assign sram_out_wen   = ~out_valid;

endmodule
