module DN (
    input clk,
    input rst_n,

    input in_valid,
    input in_sof,
    input out_ready,

    input [11:0] pixel_in,

    input [2:0] img_size,

    input [47:0] sram_rdata_DN,

    output [11:0] pixel_out,

    output in_ready,
    output out_valid,
    output out_sof,

    output [47:0] sram_wdata_DN,
    output sram_wen_DN,
    output [10:0] sram_addr_DN
);


//----------------------------------
// image size
//----------------------------------
wire [10:0] img_w, img_h;
wire [10:0] row_width    = img_h - 11'd1;
wire [10:0] column_width = img_w - 11'd1;

img_size_dec U_img_dec (.img_code(img_size), .width(img_w), .height(img_h));


//----------------------------------
// signals
//----------------------------------
localparam  S_IDLE    = 2'd0,
            S_LOAD    = 2'd1,
            S_DENOISE = 2'd2,
            S_FLUSH   = 2'd3;

reg  [1:0]  state, next_state;
reg  [10:0] row_cnt, col_cnt;
reg  [1:0]  k_cnt;
reg  [11:0] first_r0, first_r1;
reg  [59:0] col0, col1, col2, col3, col4;
reg         win_valid, win_green;

wire stall = out_valid & ~out_ready;

wire real_col  = (col_cnt <= column_width);
wire last_col  = (col_cnt == column_width + 11'd2);
wire first_row = (state == S_LOAD);
wire tail_row  = (state == S_FLUSH);
wire need_in   = real_col & (first_row | (state == S_DENOISE));

wire accept = in_valid & in_ready;
wire push   = ~stall & (state != S_IDLE) & (need_in ? (accept & (~first_row | (k_cnt == 2'd2))) : 1'b1);
wire row_end   = push & last_col;

assign in_ready = need_in & ~stall;


//----------------------------------
// FSM
//----------------------------------
always @(*) begin
    case (state)
        S_IDLE: begin
            if (in_valid)
                next_state = S_LOAD;
            else
                next_state = S_IDLE;
        end
        S_LOAD: begin
            if (row_end)
                next_state = S_DENOISE;
            else
                next_state = S_LOAD;
        end
        S_DENOISE: begin
            if (row_end && (row_cnt == row_width - 11'd2))
                next_state = S_FLUSH;
            else
                next_state = S_DENOISE;
        end
        S_FLUSH: begin
            if (row_end && (row_cnt == row_width))
                next_state = S_IDLE;
            else
                next_state = S_FLUSH;
        end
        default: next_state = S_IDLE;
    endcase
end

always @(posedge clk) begin
    if (!rst_n)
        state <= S_IDLE;
    else
        state <= next_state;
end


//----------------------------------
// new column
//----------------------------------
reg [59:0] col_in;

always @(*) begin
    if (~real_col)
        col_in = 60'd0;
    else if (first_row)
        col_in = {24'd0, first_r0, first_r1, pixel_in};
    else if (tail_row)
        col_in = {sram_rdata_DN, 12'd0};
    else
        col_in = {sram_rdata_DN, pixel_in};
end


//----------------------------------
// line buffer SRAM
//----------------------------------
assign sram_addr_DN  = real_col ? col_cnt : 11'd0;
assign sram_wdata_DN = col_in[47:0];
assign sram_wen_DN   = ~(push & real_col);


//----------------------------------
// first 3 rows column collector
//----------------------------------
always @(posedge clk) begin
    if (~rst_n) begin
        k_cnt    <= 2'd0;
        first_r0 <= 12'd0;
        first_r1 <= 12'd0;
    end
    else if (accept & first_row) begin
        k_cnt <= (k_cnt == 2'd2) ? 2'd0 : k_cnt + 2'd1;
        if (k_cnt == 2'd0) first_r0 <= pixel_in;
        if (k_cnt == 2'd1) first_r1 <= pixel_in;
    end
end


//----------------------------------
// row and column counter
//----------------------------------
always @(posedge clk) begin
    if (~rst_n) begin
        row_cnt <= 11'd0;
        col_cnt <= 11'd0;
    end
    else if (push) begin
        col_cnt <= last_col ? 11'd0 : col_cnt + 11'd1;
        if (last_col)
            row_cnt <= (row_cnt == row_width) ? 11'd0 : row_cnt + 11'd1;
    end
end


//----------------------------------
// 5 x 5 window
//----------------------------------
always @(posedge clk) begin
    if (~rst_n) begin
        col0 <= 60'd0;
        col1 <= 60'd0;
        col2 <= 60'd0;
        col3 <= 60'd0;
        col4 <= 60'd0;
        win_valid <= 1'b0;
        win_green <= 1'b0;
    end
    else if (~stall) begin
        win_valid <= push & (col_cnt >= 11'd2);
        if (push) begin
            col0 <= col1;
            col1 <= col2;
            col2 <= col3;
            col3 <= col4;
            col4 <= col_in;
            win_green <= row_cnt[0] ^ col_cnt[0];
        end
    end
end


//----------------------------------
// start of frame
//----------------------------------
reg sof_pend;

always @(posedge clk) begin
    if (~rst_n)
        sof_pend <= 1'b0;
    else if (accept & in_sof)
        sof_pend <= 1'b1;
    else if (out_valid & out_ready)
        sof_pend <= 1'b0;
end

assign out_sof = sof_pend & out_valid;


//----------------------------------
// bilateral core
//----------------------------------
DN_core U_core (
    .clk(clk),
    .rst_n(rst_n),
    .en(~stall),
    .win_valid(win_valid),
    .green_en(win_green),
    .window({col0, col1, col2, col3, col4}),
    .out_valid(out_valid),
    .pixel_out(pixel_out)
);

endmodule
