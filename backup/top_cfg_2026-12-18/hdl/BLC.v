
module BLC#(
    parameter BLC_WIDTH = 12
)(
    input clk,
    input rst_n,
    
    input in_valid,
    input in_sof,
    input out_ready,

    input [BLC_WIDTH-1:0] pixel_in,

    input [2:0] img_size,

    output reg in_ready,
    output reg out_valid,
    output reg out_sof,
    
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

reg [1:0] state, nxt_state;

reg [10:0] row_cnt, column_cnt;
reg sof;
reg result_valid;
reg activate;
reg last_column;

wire stall  = (~in_valid) | (out_valid & ~out_ready);
wire finish = activate & (row_cnt == row_width) & last_column;



always @(*) begin
    case (state)
        S_IDLE:  begin nxt_state =  in_valid ? S_CORE : S_IDLE;                      end
        S_CORE:  begin nxt_state =  finish   ? S_IDLE : stall   ?  S_STALL : S_CORE; end
        S_STALL: begin nxt_state =  !stall   ? S_CORE : S_STALL;                     end
        default: begin nxt_state =  S_IDLE;                                          end
    endcase
end

always @(posedge clk) begin
    if (~rst_n)
        state <= S_IDLE;
    else
        state <= nxt_state;
end

always @(*) begin
    activate  = 1'b0;
    in_ready  = 1'b0;
    out_valid = 1'b0;
    last_column = 1'b0;
    case (state)    
        S_IDLE:  begin  activate = 1'b0   ; in_ready = 1'b0                      ; out_valid = result_valid;                                                end
        S_CORE:  begin  activate = ~stall ; in_ready = !result_valid | out_ready ; out_valid = result_valid;   last_column = (column_cnt == column_width);  end
        S_STALL: begin  activate = 1'b0   ; in_ready = 1'b0                      ; out_valid = result_valid;                                                end
        default: ;
    endcase 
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
        out_sof <= 1'b0;
    else if (activate)
        out_sof <= in_sof;
    else
        out_sof <= out_sof;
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



endmodule


