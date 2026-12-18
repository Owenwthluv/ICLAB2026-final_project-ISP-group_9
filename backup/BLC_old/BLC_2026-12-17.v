
module BLC#(
    parameter BLC_WIDTH = 12
)(
    input clk,
    input rst_n,
    
    input in_valid,
    input out_ready,

    input [BLC_WIDTH-1:0] pixel_in,

    input [2:0] img_size,

    output in_ready,
    output out_valid,
    
    output reg [BLC_WIDTH-1:0] pixel_out 
);


//----------------------------------
// black level
//----------------------------------
localparam [BLC_WIDTH-1:0] BLACK_LEVEL_R  = 256,
                           BLACK_LEVEL_GR = 256,
                           BLACK_LEVEL_GB = 256,
                           BLACK_LEVEL_B  = 256;


//----------------------------------
// row and column width decode
//----------------------------------
wire [10:0] img_w, img_h;
wire [10:0] row_width    = img_h - 11'd1;
wire [10:0] column_width = img_w - 11'd1;

img_size_dec U_img_dec (.img_code(img_size), .width(img_w), .height(img_h));


//----------------------------------
// BLC fsm
//----------------------------------
localparam  S_IDLE  = 2'b00,
            S_CORE  = 2'b01,
            S_STALL = 2'b10;

reg [1:0] state, next_state;

reg [10:0] row_cnt, column_cnt;
reg sof;
reg result_valid;

wire stall = (~in_valid) | (out_valid & ~out_ready);

wire activate = (state == S_CORE) & (~stall);

wire last_column = (column_cnt == column_width);
wire finish = (row_cnt == row_width) & last_column;

always @(*) begin
    case (state)
    S_IDLE: begin
        if (in_valid)
            next_state = S_CORE;
        else
            next_state = S_IDLE;
    end

    S_CORE: begin
        if (activate & finish)
            next_state = S_IDLE;
        else if (stall)
            next_state = S_STALL;
        else
            next_state = S_CORE;
    end

    S_STALL: begin
        if (stall)
            next_state = S_STALL;
        else
            next_state = S_CORE;
    end

    default: next_state = S_IDLE;
    endcase
end

always @(posedge clk) begin
    if (~rst_n)
        state <= S_IDLE;
    else
        state <= next_state;
end


//----------------------------------
// start of frame
//----------------------------------
always @(posedge clk) begin
    if (~rst_n)
        sof <= 1'b1;
    else if (state == S_IDLE)
        sof <= 1'b1;
    else if (sof & activate & (row_cnt == 11'd2) & last_column)
        sof <= 1'b0;
    else
        sof <= sof;
end


//----------------------------------
// row and column counter
//----------------------------------
wire row_wrap = sof ? ((row_cnt == 11'd2) & ~last_column) : (row_cnt == row_width);

wire row_cnt_en = sof ? (activate) : (last_column & activate);
wire col_cnt_en = sof ? (activate & (row_cnt == 11'd2)) : (activate);

always @(posedge clk) begin
    if (~rst_n)
        row_cnt <= 11'b0;
    else if (~row_cnt_en)
        row_cnt <= row_cnt;
    else if (row_wrap)
        row_cnt <= 11'b0;
    else
        row_cnt <= row_cnt + 1'b1;
end

always @(posedge clk) begin
    if (~rst_n)
        column_cnt <= 11'b0;
    else if (~col_cnt_en)
        column_cnt <= column_cnt;
    else if (last_column)
        column_cnt <= 11'b0;
    else
        column_cnt <= column_cnt + 1'b1;
end


//----------------------------------
// BLC core
//----------------------------------
wire [1:0] pixel_type = {row_cnt[0], column_cnt[0]};

reg [BLC_WIDTH-1:0] black_level;

always @(*) begin
    case (pixel_type)
    2'b00: black_level = BLACK_LEVEL_R;
    2'b01: black_level = BLACK_LEVEL_GR;
    2'b10: black_level = BLACK_LEVEL_GB;
    2'b11: black_level = BLACK_LEVEL_B;
    default: black_level = {(BLC_WIDTH){1'b0}};
    endcase
end

wire zero_en = (black_level < pixel_in);

always @(posedge clk) begin
    if (~rst_n)
        pixel_out <= {(BLC_WIDTH){1'b0}};
    else begin
        case ({zero_en, activate})
        2'b01: pixel_out <= {(BLC_WIDTH){1'b0}};
        2'b11: pixel_out <= pixel_in - black_level;
        default: pixel_out <= pixel_out;
        endcase
    end
end

always @(posedge clk) begin
    if (~rst_n)
        result_valid <= 1'b0;
    else if (activate)
        result_valid <= 1'b1;
    else if (out_ready)
        result_valid <= 1'b0;
    else
        result_valid <= result_valid;
end


//----------------------------------
// in_ready and out_valid
//----------------------------------
assign in_ready = (state == S_CORE) & ((~out_valid) | out_ready);
assign out_valid = result_valid;

endmodule


