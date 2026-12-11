
module BLC#(
    parameter BLC_WIDTH = 12
)(
    input clk,
    input rst_n,
    
    input param_set,

    input in_valid,
    input out_ready,

    input [BLC_WIDTH-1:0] pixel_in,
    input [BLC_WIDTH-1:0] black_level_r, black_level_gr, black_level_gb, black_level_b,

    input [2:0] img_size,

    output in_ready,
    output out_valid,
    
    output reg [BLC_WIDTH-1:0] pixel_out 
);


//----------------------------------
// row and column width decode
//----------------------------------
reg [10:0] row_width, column_width;

always @(*) begin
    case (img_size)
    3'd0: begin
        row_width = 11'd255;
        column_width = 11'd255;
    end
    3'd1: begin
        row_width = 11'd511;
        column_width = 11'd511;
    end
    3'd2: begin
        row_width = 11'd479;
        column_width = 11'd639;
    end
    3'd3: begin
        row_width = 11'd719;
        column_width = 11'd1279;
    end
    3'd4: begin
        row_width = 11'd1079;
        column_width = 11'd1919;
    end
    default: begin
        row_width = 11'd0;
        column_width = 11'd0;
    end
    endcase
end


//----------------------------------
// save all parameters
//----------------------------------
reg [BLC_WIDTH-1:0] black_r_reg, black_gr_reg, black_gb_reg, black_b_reg;
reg [10:0] row_width_reg;
reg [10:0] column_width_reg;

always @(posedge clk) begin
    if (~rst_n) begin
        black_r_reg <= {(BLC_WIDTH){1'b0}};
        black_gr_reg <= {(BLC_WIDTH){1'b0}};
        black_gb_reg <= {(BLC_WIDTH){1'b0}};
        black_b_reg <= {(BLC_WIDTH){1'b0}};
    end
    else if (param_set) begin
        black_r_reg <= black_level_r;
        black_gr_reg <= black_level_gr;
        black_gb_reg <= black_level_gb;
        black_b_reg <= black_level_b;
    end
    else begin
        black_r_reg <= black_r_reg;
        black_gr_reg <= black_gr_reg;
        black_gb_reg <= black_gb_reg;
        black_b_reg <= black_b_reg;
    end
end

always @(posedge clk) begin
    if (~rst_n) begin
        row_width_reg <= 11'b0;
        column_width_reg <= 11'b0;
    end
    else if (param_set) begin
        row_width_reg <= row_width;
        column_width_reg <= column_width;
    end
    else begin
        row_width_reg <= row_width_reg;
        column_width_reg <= column_width_reg;
    end
end


//----------------------------------
// BLC fsm
//----------------------------------
localparam  S_IDLE = 2'b00,
            S_CORE = 2'b01,
            S_STALL = 2'b10,
            S_DONE = 2'b11;

reg [1:0] state, next_state;

wire BLC_start = in_valid & in_ready;
wire BLC_finish = out_valid & out_ready;

wire enter_stall;

wire all_done;

reg last_pending;

always @(posedge clk) begin
    if (~rst_n)
        last_pending <= 1'b0;
    else if (BLC_start)
        last_pending <= all_done;
    else if ((state == S_DONE) && BLC_finish)
        last_pending <= 1'b0;
    else 
        last_pending <= last_pending;
end

always @(*) begin
    case (state)
    S_IDLE: begin
        if (BLC_start && all_done)
            next_state = S_DONE;
        else if (BLC_start)
            next_state = S_CORE;
        else
            next_state = S_IDLE;
    end

    S_CORE: begin
        if (enter_stall)
            next_state = S_STALL;
        else if (BLC_start && all_done)
            next_state = S_DONE;
        else
            next_state = S_CORE;
    end

    S_STALL: begin
        if (BLC_finish) begin
            if (last_pending)
                next_state = S_DONE;
            else
                next_state = S_CORE;
        end
        else
            next_state = S_STALL;
    end
    S_DONE: begin
        if (BLC_finish)
            next_state = S_IDLE;
        else
            next_state = S_DONE; 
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
// row and column counter
//----------------------------------
reg [10:0] row_cnt, column_cnt;

wire first_window = (row_cnt < 2'd3) & ((row_cnt != 2'd2) | (column_cnt < column_width_reg));

wire last_row = first_window ? (row_cnt == 2'd2) : (row_cnt == row_width_reg);
wire last_column = (column_cnt == column_width_reg);

wire row_cnt_en = first_window ? (BLC_start) : (last_column & BLC_start);
wire col_cnt_en = first_window ? (BLC_start & last_row) : (BLC_start); 

always @(posedge clk) begin
    if (~rst_n)
        row_cnt <= 11'b0;
    else if (~row_cnt_en)
        row_cnt <= row_cnt;
    else if (last_row)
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
    2'b00: black_level = black_r_reg;
    2'b01: black_level = black_gr_reg;
    2'b10: black_level = black_gb_reg;
    2'b11: black_level = black_b_reg;
    default: black_level = {(BLC_WIDTH){1'b0}};
    endcase
end

wire zero_en = (black_level < pixel_in);

reg [BLC_WIDTH-1:0] result, result_reg;

always @(posedge clk) begin
    if (~rst_n)
        result <= {(BLC_WIDTH){1'b0}};
    else begin
        case ({zero_en, BLC_start})
        2'b01: result <= {(BLC_WIDTH){1'b0}};
        2'b11: result <= pixel_in - black_level;
        default: result <= result;
        endcase
    end
end

assign enter_stall = (state == S_CORE) & out_valid & (~out_ready);

always @(posedge clk) begin
    if (~rst_n)
        result_reg <= {(BLC_WIDTH){1'b0}};
    else if (enter_stall)
        result_reg <= result;
end

reg result_valid;

wire result_sent = BLC_finish & ((state == S_CORE) | (state == S_DONE));

always @(posedge clk) begin
    if (~rst_n)
        result_valid <= 1'b0;
    else begin
        case ({result_sent, BLC_start, enter_stall})
        3'b001: result_valid <= 1'b0;
        3'b010: result_valid <= 1'b1;
        3'b011: result_valid <= 1'b1;
        3'b100: result_valid <= 1'b0;
        3'b110: result_valid <= 1'b1;
        default: result_valid <= result_valid;
        endcase
    end
end

always @(*) begin
    if (state == S_STALL)
        pixel_out = result_reg;
    else
        pixel_out = result;
end

assign all_done = last_column & last_row;


//----------------------------------
// in_ready and out_valid
//----------------------------------
assign in_ready = (state == S_IDLE) | (state == S_CORE);
assign out_valid = (state == S_STALL) | result_valid;

endmodule


