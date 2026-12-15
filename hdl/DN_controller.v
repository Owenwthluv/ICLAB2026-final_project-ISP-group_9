module DN_controller (
    input          clk,
    input          rst_n,
    input          core_start,
    input          in_load_done,
    input          l_w_finish,
    input          cal_finish,
    input          out_ready,
    input  [10:0]  row_width,
    input  [10:0]  column_width,

    output         in_reg_set,
    output         out_valid,
    output         in_en,
    output         l_w_start,
    output         cal_start,
    output         DN_finish,
    output         core_busy,
    output reg [10:0] row_cen_cnt,
    output reg [10:0] col_cen_cnt
);

//----------------------------------
// Signal declaration
//----------------------------------
localparam  S_IDLE    = 3'd0,
            S_LOAD_IN = 3'd1,
            S_LOAD_W  = 3'd2,
            S_CAL     = 3'd3,
            S_OUT     = 3'd4;

reg [2:0] state, next_state;
reg w_en_reg, cal_en_reg;
wire w_en, cal_en;
wire last_row, last_column;
wire row_cnt_en;
wire last2_col_en;

//----------------------------------
// FSM 
//----------------------------------
assign core_busy = (state != S_IDLE);
assign in_en = (state == S_LOAD_IN);
assign w_en = (state == S_LOAD_W);
assign cal_en = (state == S_CAL);
assign last2_col_en = (col_cen_cnt > (column_width - 11'd2));

always @(*) begin
    case (state)
        S_IDLE: begin
            if (core_start)
                next_state = S_LOAD_IN;
            else
                next_state = S_IDLE;
        end
        S_LOAD_IN: begin
            if (in_load_done)
                next_state = S_LOAD_W;
            else
                next_state = S_LOAD_IN;
        end
        S_LOAD_W: begin
            if (l_w_finish)
                next_state = S_CAL;
            else
                next_state = S_LOAD_W;
        end
        S_CAL: begin
            if (cal_finish)
                next_state = S_OUT;
            else
                next_state = S_CAL;
        end
        S_OUT: begin
            if (DN_finish) begin
                if (last2_col_en)
                    next_state = S_LOAD_IN;
                else
                    next_state = S_IDLE;
            end
            else
                next_state = S_OUT;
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
// Weight / calculation start one-pulses
//----------------------------------
always @(posedge clk) begin
    if (!rst_n) begin
        w_en_reg <= 1'b0;
        cal_en_reg <= 1'b0;
    end
    else begin
        w_en_reg <= w_en;
        cal_en_reg <= cal_en;
    end
end

assign l_w_start = w_en & (~w_en_reg);
assign cal_start = cal_en & (~cal_en_reg);

//----------------------------------
// Center counters 
//----------------------------------
assign last_row = (row_cen_cnt == row_width);
assign last_column = (col_cen_cnt == column_width);
assign row_cnt_en = last_column & cal_en & cal_finish;

always @(posedge clk) begin
    if (!rst_n)
        col_cen_cnt <= 11'd0;
    else if (cal_en & cal_finish) begin
        if (last_column)
            col_cen_cnt <= 11'd0;
        else
            col_cen_cnt <= col_cen_cnt + 1'b1;
    end
    else
        col_cen_cnt <= col_cen_cnt;
end

always @(posedge clk) begin
    if (!rst_n)
        row_cen_cnt <= 11'd0;
    else if (row_cnt_en) begin
        if (last_row)
            row_cen_cnt <= 11'd0;
        else
            row_cen_cnt <= row_cen_cnt + 1'b1;
    end
    else
        row_cen_cnt <= row_cen_cnt;
end

//----------------------------------
// Output handshake and window setup 
//----------------------------------
assign out_valid = (state == S_OUT);
assign DN_finish = out_valid & out_ready;
assign in_reg_set = ((state == S_IDLE) & core_start) | (DN_finish & last2_col_en);

endmodule
