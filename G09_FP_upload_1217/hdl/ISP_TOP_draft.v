//==============================================================================
// ISP top (draft structure)
//==============================================================================
module ISP (
    // system
    input             clk,
    input             s_rst_n,

    // control
    input             enable,
    output            busy,
    output reg        done,

    // instruction
    input      [2:0]  img_size,

    // configuration
    input             cfg_valid,
    output            cfg_ready,
    input      [9:0]  cfg_addr,
    input      [31:0] cfg_wdata,

    // input SRAM
    input      [11:0] sram_data_in,
    output     [20:0] sram_raddr_in,

    // denoising line buffers
    input      [47:0] sram_rdata_DN,
    output     [10:0] sram_addr_DN,
    output     [47:0] sram_wdata_DN,
    output            sram_wen_DN,

    // demosaicing line buffers
    input      [47:0] sram_rdata_DM,
    output     [10:0] sram_raddr_DM,
    output     [10:0] sram_waddr_DM,
    output     [47:0] sram_wdata_DM,
    output            sram_wen_DM,

    // output SRAM
    output     [23:0] sram_wdata_out,
    output     [20:0] sram_waddr_out,
    output            sram_wen_out
);

//------------------------------------------------------------------------------
// Top FSM
//------------------------------------------------------------------------------
localparam IDLE = 2'd0, RUN = 2'd1, DONE = 2'd2;

reg  [1:0]  state, nxt_state;
reg  [2:0]  size_r;
wire [10:0] img_w, img_h;
reg  [20:0] total_px;
wire        start;
wire        frame_last;

always @(*) begin
    case (state)
        IDLE:    nxt_state = enable     ? RUN  : IDLE;
        RUN:     nxt_state = frame_last ? DONE : RUN;
        default: nxt_state = enable     ? RUN  : IDLE;
    endcase
end

always @(posedge clk) begin
    if (!s_rst_n) state <= IDLE;
    else          state <= nxt_state;
end

wire idle = (state == IDLE) || (state == DONE);
assign busy  = ~idle;
assign start = idle && enable;

// image size
always @(posedge clk) begin
    if (!s_rst_n)            size_r <= 3'd0;
    else if (start)          size_r <= img_size;
end

img_size_dec U_size (.img_code(size_r), .width(img_w), .height(img_h));

// pixel count
always @(*) begin
    case (size_r)
        3'd0:    total_px = 21'd65536;
        3'd1:    total_px = 21'd262144;
        3'd2:    total_px = 21'd307200;
        3'd3:    total_px = 21'd921600;
        default: total_px = 21'd2073600;
    endcase
end

always @(posedge clk) begin
    if (!s_rst_n) done <= 1'b0;
    else          done <= frame_last;
end

// feed counter / AWB reset
reg pass;
reg awb_rst_n;

always @(posedge clk) begin
    if (!s_rst_n)   pass <= 1'b0;
    else if (start) pass <= ~pass;
end

always @(posedge clk) begin
    if (!s_rst_n) awb_rst_n <= 1'b0;
    else          awb_rst_n <= ~(start & ~pass);
end

//------------------------------------------------------------------------------
// Configuration registers
//------------------------------------------------------------------------------
wire [11:0] bl_r, bl_gr, bl_gb, bl_b;
wire [15:0] c00, c01, c02, c10, c11, c12, c20, c21, c22;

assign cfg_ready = idle;

cfg_regs U_cfg (
    .clk      (clk),          .s_rst_n   (s_rst_n),
    .cfg_valid(cfg_valid),    .cfg_ready (cfg_ready),
    .cfg_addr (cfg_addr),     .cfg_wdata (cfg_wdata),
    .bl_r     (bl_r),         .bl_gr     (bl_gr),
    .bl_gb    (bl_gb),        .bl_b      (bl_b),
    .c00(c00), .c01(c01), .c02(c02),
    .c10(c10), .c11(c11), .c12(c12),
    .c20(c20), .c21(c21), .c22(c22)
);

//------------------------------------------------------------------------------
// Read controller (input SRAM, 1-cycle latency, 2-entry FIFO)
// first 3 rows column by column, then raster
//------------------------------------------------------------------------------
reg  [20:0] rd_cnt;
reg  [20:0] rd_addr;
reg  [1:0]  rd_k;
reg  [10:0] rd_col;
reg         rd_first;
reg         rd_pend;
reg         rd_sof;
reg  [11:0] fifo_d [0:1];
reg         fifo_wp, fifo_rp;
reg  [1:0]  fifo_cnt;

wire        blc_in_ready;
wire        src_valid = (fifo_cnt != 2'd0);
wire [11:0] src_data  = fifo_d[fifo_rp];
wire        src_sof   = rd_sof;
wire        src_pop   = src_valid && blc_in_ready;
wire        rd_issue  = (state == RUN) && (rd_cnt < total_px)
                     && ((fifo_cnt + rd_pend) < 2'd2 || src_pop);

assign sram_raddr_in = rd_addr;

always @(posedge clk) begin
    if (!s_rst_n || start) begin
        rd_cnt   <= 21'd0;
        rd_addr  <= 21'd0;
        rd_k     <= 2'd0;
        rd_col   <= 11'd0;
        rd_first <= 1'b1;
        rd_pend  <= 1'b0;
        rd_sof   <= 1'b1;
        fifo_wp  <= 1'b0;
        fifo_rp  <= 1'b0;
        fifo_cnt <= 2'd0;
    end
    else begin
        rd_pend <= rd_issue;
        if (rd_issue) begin
            rd_cnt <= rd_cnt + 21'd1;
            if (~rd_first)
                rd_addr <= rd_addr + 21'd1;
            else if (rd_k != 2'd2) begin
                rd_k    <= rd_k + 2'd1;
                rd_addr <= rd_addr + {10'd0, img_w};
            end
            else begin
                rd_k <= 2'd0;
                if (rd_col == img_w - 11'd1) begin
                    rd_first <= 1'b0;
                    rd_addr  <= rd_addr + 21'd1;
                end
                else begin
                    rd_col  <= rd_col + 11'd1;
                    rd_addr <= rd_addr - {9'd0, img_w, 1'b0} + 21'd1;
                end
            end
        end
        if (rd_pend) begin
            fifo_d[fifo_wp] <= sram_data_in;
            fifo_wp         <= ~fifo_wp;
        end
        if (src_pop) begin
            fifo_rp <= ~fifo_rp;
            rd_sof  <= 1'b0;
        end
        fifo_cnt <= fifo_cnt + rd_pend - src_pop;
    end
end

//------------------------------------------------------------------------------
// Streaming core: BLC -> denoise -> demosaic -> AWB -> CCM -> gamma
// every stage: in_valid/in_ready/in_sof -> out_valid/out_ready/out_sof
//------------------------------------------------------------------------------
wire        blc_valid, dn_valid, dm_valid, awb_valid, ccm_valid, gm_valid;
wire        blc_sof,   dn_sof,   dm_sof,   awb_sof,   ccm_sof,   gm_sof;
wire        dn_in_ready, dm_in_ready, awb_in_ready, ccm_in_ready, gm_in_ready;
wire [11:0] blc_data, dn_data;
wire [11:0] dm_r,  dm_g,  dm_b;
wire [11:0] awb_r, awb_g, awb_b;
wire [11:0] ccm_r, ccm_g, ccm_b;
wire [7:0]  gm_r,  gm_g,  gm_b;

// BLC
BLC #(.BLC_WIDTH(12)) U_blc (
    .clk      (clk),          .rst_n     (s_rst_n),
    .img_size (size_r),
    .in_valid (src_valid),    .in_ready  (blc_in_ready), .in_sof   (src_sof),
    .pixel_in (src_data),
    .black_level_r (bl_r),    .black_level_gr(bl_gr),
    .black_level_gb(bl_gb),   .black_level_b (bl_b),
    .out_valid(blc_valid),    .out_ready (dn_in_ready),  .out_sof  (blc_sof),
    .pixel_out(blc_data)
);

// denoise
DN U_dn (
    .clk          (clk),           .rst_n        (s_rst_n),
    .img_size     (size_r),
    .in_valid     (blc_valid),     .in_ready     (dn_in_ready),  .in_sof   (blc_sof),
    .pixel_in     (blc_data),
    .out_valid    (dn_valid),      .out_ready    (dm_in_ready),  .out_sof  (dn_sof),
    .pixel_out    (dn_data),
    .sram_addr_DN (sram_addr_DN),  .sram_wdata_DN(sram_wdata_DN),
    .sram_wen_DN  (sram_wen_DN),   .sram_rdata_DN(sram_rdata_DN)
);

// demosaic
demosaic #(.MAX_W(1920)) U_dm (
    .clk      (clk),          .s_rst_n   (s_rst_n),
    .img_size (size_r),
    .in_valid (dn_valid),     .in_ready  (dm_in_ready),  .in_sof   (dn_sof),
    .pixel    (dn_data),
    .lb_raddr (sram_raddr_DM), .lb_waddr (sram_waddr_DM),
    .lb_wdata (sram_wdata_DM), .lb_wen   (sram_wen_DM),  .lb_rdata (sram_rdata_DM),
    .out_ready(awb_in_ready), .out_valid (dm_valid),     .out_sof  (dm_sof),
    .R_pixel  (dm_r),         .G_pixel   (dm_g),         .B_pixel  (dm_b)
);

// AWB
AWB U_awb (
    .clk      (clk),          .rst_n     (awb_rst_n),
    .r_in     (dm_r),         .g_in      (dm_g),         .b_in     (dm_b),
    .in_valid (dm_valid),     .in_ready  (awb_in_ready),
    .in_sof   (dm_sof),       .img_size  (size_r),
    .r_out    (awb_r),        .g_out     (awb_g),        .b_out    (awb_b),
    .out_valid(awb_valid),    .out_ready (ccm_in_ready), .out_sof  (awb_sof)
);

// CCM
CCM U_ccm (
    .clk      (clk),          .rst_n     (s_rst_n),
    .in_valid (awb_valid),    .in_ready  (ccm_in_ready), .in_sof   (awb_sof),
    .r_in     (awb_r),        .g_in      (awb_g),        .b_in     (awb_b),
    .out_valid(ccm_valid),    .out_ready (gm_in_ready),  .out_sof  (ccm_sof),
    .r_out    (ccm_r),        .g_out     (ccm_g),        .b_out    (ccm_b),
    .c00(c00), .c01(c01), .c02(c02),
    .c10(c10), .c11(c11), .c12(c12),
    .c20(c20), .c21(c21), .c22(c22)
);

// gamma
GAMMA U_gamma (
    .clk      (clk),          .rst_n     (s_rst_n),
    .in_valid (ccm_valid),    .in_ready  (gm_in_ready),  .in_sof   (ccm_sof),
    .r_in     (ccm_r),        .g_in      (ccm_g),        .b_in     (ccm_b),
    .out_valid(gm_valid),     .out_ready (1'b1),         .out_sof  (gm_sof),
    .r_out    (gm_r),         .g_out     (gm_g),         .b_out    (gm_b)
);

//------------------------------------------------------------------------------
// Write controller (output SRAM)
//------------------------------------------------------------------------------
reg [20:0] wr_cnt;

always @(posedge clk) begin
    if (!s_rst_n || start) wr_cnt <= 21'd0;
    else if (gm_valid)     wr_cnt <= gm_sof ? 21'd1 : wr_cnt + 21'd1;
end

wire [20:0] wr_addr = gm_sof ? 21'd0 : wr_cnt;

assign frame_last     = gm_valid && (wr_addr == total_px - 21'd1);
assign sram_waddr_out = wr_addr;
assign sram_wdata_out = {gm_r, gm_g, gm_b};
assign sram_wen_out   = ~gm_valid;

endmodule
