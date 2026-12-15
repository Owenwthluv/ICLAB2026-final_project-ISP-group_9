module DN_top (
    input clk,
    input rst_n,

    input in_valid,
    input out_ready,

    input [11:0] pixel_in,
    
    input [2:0] img_size,

    input [47:0] sram_rdata_DN,

    output [11:0] pixel_out,

    output in_ready,
    output out_valid,

    output [47:0] sram_wdata_DN, 
    output sram_wen_DN,
    output [10:0] sram_addr_DN
);


//----------------------------------
// signals
//----------------------------------
wire in_en, in_load_done, in_reg_set;
wire core_busy, core_start;
wire DN_finish;
wire [10:0] row_width, column_width;
wire [59:0] linebuffer;
wire cal_start, cal_finish;
wire [155:0] window;

wire [59:0] in_column0, in_column1, in_column2, in_column3, in_column4;
wire green_en;
wire [3:0] edge_side, margin_side;

wire l_w_start, l_w_finish;
wire [103:0] Wr, Ws;
wire [11:0] distance;
wire [7:0] Ws_LUT;

wire [11:0] quotient; 
wire div_done, div_start;
wire [31:0] dividend;
wire [19:0] divisor;

wire [10:0] row_cen_cnt, col_cen_cnt;




//----------------------------------
// save input from blc 
//----------------------------------
wire in_en_buffer = in_en & (col_cen_cnt <= (column_width - 11'd2));

DN_buffer u_DN_buffer_0(
    .clk(clk),
    .rst_n(rst_n),
    .in_valid(in_valid),
    .sram_rdata_DN(sram_rdata_DN),
    .in_load_done(in_load_done),
    .pixel_in(pixel_in),
    .in_en(in_en_buffer),
    .core_busy(core_busy),
    .row_width(row_width),
    .column_width(column_width),
    .linebuffer(linebuffer),
    .in_ready(in_ready),
    .sram_addr_DN(sram_addr_DN),
    .sram_wen_DN(sram_wen_DN),
    .sram_wdata_DN(sram_wdata_DN),
    .core_start(core_start)
);


//----------------------------------
// denoising calculation core
//----------------------------------
DN_cal_core u_DN_cal_core_0(
    .clk(clk),
    .rst_n(rst_n),
    .cal_start(cal_start),
    .window(window),
    .Wr(Wr),
    .Ws(Ws),
    .quotient(quotient),
    .div_done(div_done),
    .div_start(div_start),
    .dividend(dividend),
    .divisor(divisor),
    .pixel_out(pixel_out),
    .cal_finish(cal_finish)
);


//----------------------------------
// denoising module controller
//----------------------------------
DN_controller u_DN_controller_0(
    .clk(clk),
    .rst_n(rst_n),
    .core_start(core_start),
    .in_load_done(in_load_done),
    .l_w_finish(l_w_finish),
    .cal_finish(cal_finish),
    .out_ready(out_ready),
    .row_width(row_width),
    .column_width(column_width),
    .in_reg_set(in_reg_set),
    .out_valid(out_valid),
    .in_en(in_en),
    .l_w_start(l_w_start),
    .cal_start(cal_start),
    .DN_finish(DN_finish),
    .core_busy(core_busy),
    .row_cen_cnt(row_cen_cnt),
    .col_cen_cnt(col_cen_cnt)
);


//----------------------------------
// divider for denoising
//----------------------------------
DN_divider u_DN_divider_0(
    .clk(clk),
    .rst_n(rst_n),
    .quotient(quotient),
    .div_done(div_done),
    .div_start(div_start),
    .dividend(dividend),
    .divisor(divisor)
);


//----------------------------------
// denoising information generator
//----------------------------------
DN_info_gen u_DN_info_gen_0(
    .img_size(img_size),
    .row_cen_cnt(row_cen_cnt),
    .col_cen_cnt(col_cen_cnt),
    .in_column0(in_column0),
    .in_column1(in_column1),
    .in_column2(in_column2),
    .in_column3(in_column3),
    .in_column4(in_column4),
    .green_en(green_en),
    .edge_side(edge_side),
    .margin_side(margin_side),
    .window(window),
    .row_width(row_width),
    .column_width(column_width)
);


//----------------------------------
// LUT for exponential calculation
//----------------------------------
DN_LUT u_DN_LUT_0(
    .clk(clk),
    .rst_n(rst_n),
    .distance(distance),
    .Ws_LUT(Ws_LUT)
);


//----------------------------------
// biliteral weight generator
//----------------------------------
localparam  W_D0 = 8'd255,
            W_D2 = 8'd164,
            W_D4 = 8'd105,
            W_D8 = 8'd43;

DN_weight_gen #(
    .W_D0(W_D0),
    .W_D2(W_D2),
    .W_D4(W_D4),
    .W_D8(W_D8)
) u_DN_weight_gen_0 (
    .clk(clk),
    .rst_n(rst_n),
    .window(window),
    .g_en(green_en),
    .Ws_LUT(Ws_LUT),
    .l_w_start(l_w_start),
    .Wr(Wr),
    .Ws(Ws),
    .distance(distance),
    .l_w_finish(l_w_finish)
);


//----------------------------------
// 5 x 5 window generator
//----------------------------------
DN_window_reg u_DN_window_reg_0(
    .clk(clk),
    .rst_n(rst_n),
    .in_reg_set(in_reg_set),
    .in_en(in_en),
    .linebuffer0(linebuffer[59:48]),
    .linebuffer1(linebuffer[47:36]),
    .linebuffer2(linebuffer[35:24]),
    .linebuffer3(linebuffer[23:12]),
    .linebuffer4(linebuffer[11:0]),
    .edge_side(edge_side),
    .margin_side(margin_side),
    .in_column0(in_column0),
    .in_column1(in_column1),
    .in_column2(in_column2),
    .in_column3(in_column3),
    .in_column4(in_column4),
    .load_done(in_load_done)
);


endmodule