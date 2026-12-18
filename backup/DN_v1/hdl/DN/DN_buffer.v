module DN_buffer (
    input         clk,
    input         rst_n,
    input         in_valid,
    input  [47:0] sram_rdata_DN,
    input         in_load_done,
    input  [11:0] pixel_in,
    input         in_en,
    input         core_busy,
    input  [10:0] row_width,
    input  [10:0] column_width,

    output [59:0] linebuffer,
    output        in_ready,
    output [10:0] sram_addr_DN,
    output        sram_wen_DN,
    output [47:0] sram_wdata_DN,
    output        core_start
);

//----------------------------------
// FSM and signal declaration
//----------------------------------
localparam  S_IDLE = 2'd0,
            S_WAIT = 2'd1,
            S_SEND = 2'd2;
reg [1:0] state, next_state;

reg [10:0] row_in_cnt, col_in_cnt;
reg [10:0] row_DN_cnt, col_DN_cnt;

reg [59:0] line_buffer0, line_buffer1, line_buffer2;
reg [59:0] line_buffer0_in, line_buffer1_in, line_buffer2_in;
reg [59:0] line_buffer0_sel, line_buffer1_sel, line_buffer2_sel;

wire blc_received, DN_received;
wire first_out_row, last_row_in, last_col_in;
wire row_in_cnt_en, col_in_cnt_en;
wire first_DN_row, second_DN_row, last2_DN_row;
wire last_row_DN, last_col_DN;
wire new_data_en;
wire load_en;
wire window_load_done, send_finish;

assign in_ready = (state == S_IDLE) & new_data_en;
assign blc_received = in_ready & in_valid;
assign DN_received = (state == S_SEND) & in_en;
assign core_start = (state == S_WAIT) & (~core_busy);
assign send_finish = DN_received & in_load_done;
assign load_en = blc_received | ((state == S_IDLE) & last2_DN_row);

always @(*) begin
    case (state)
        S_IDLE: begin
            if (window_load_done)
                next_state = S_WAIT;
            else
                next_state = S_IDLE;
        end
        S_WAIT: begin
            if (core_start)
                next_state = S_SEND;
            else
                next_state = S_WAIT;
        end
        S_SEND: begin
            if (~send_finish) 
                next_state = S_SEND;
            else 
                next_state = S_IDLE;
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
// BLC input counter
//----------------------------------
assign first_out_row = (row_in_cnt < 11'd3) & ((row_in_cnt != 11'd2) | (col_in_cnt < column_width));
assign last_row_in = first_out_row ? (row_in_cnt == 11'd2) : (row_in_cnt == row_width);
assign last_col_in = (col_in_cnt == column_width);

assign row_in_cnt_en = (first_out_row ? load_en : (last_col_in & blc_received)) & new_data_en;
assign col_in_cnt_en = last2_DN_row ? load_en : first_out_row ? (last_row_in & blc_received) : load_en;

always @(posedge clk) begin
    if (!rst_n)
        row_in_cnt <= 11'd0;
    else if (row_in_cnt_en) begin
        if (last_row_in)
            row_in_cnt <= 11'd0;
        else
            row_in_cnt <= row_in_cnt + 1'b1;
    end
    else
        row_in_cnt <= row_in_cnt;
end

always @(posedge clk) begin
    if (!rst_n)
        col_in_cnt <= 11'd0;
    else if (col_in_cnt_en) begin
        if (last_col_in)
            col_in_cnt <= 11'd0;
        else
            col_in_cnt <= col_in_cnt + 1'b1;
    end
    else
        col_in_cnt <= col_in_cnt;
end


//----------------------------------
// DN output counter 
//----------------------------------
assign last_row_DN = (row_DN_cnt == row_width);
assign last_col_DN = (col_DN_cnt == column_width);

assign first_DN_row = (row_DN_cnt == 11'd0);
assign second_DN_row = (row_DN_cnt == 11'd1);
assign last2_DN_row = (row_DN_cnt >= (row_width - 11'd1));

always @(posedge clk) begin
    if (!rst_n)
        row_DN_cnt <= 11'd0;
    else if (DN_received && last_col_DN) begin
        if (last_row_DN)
            row_DN_cnt <= 11'd0;
        else
            row_DN_cnt <= row_DN_cnt + 1'b1;
    end
    else
        row_DN_cnt <= row_DN_cnt;
end

always @(posedge clk) begin
    if (!rst_n)
        col_DN_cnt <= 11'd0;
    else if (DN_received) begin
        if (last_col_DN)
            col_DN_cnt <= 11'd0;
        else
            col_DN_cnt <= col_DN_cnt + 1'b1;
    end
    else
        col_DN_cnt <= col_DN_cnt;
end

assign new_data_en = ~last2_DN_row;


//----------------------------------
// First DN row
//----------------------------------
always @(*) begin
    case (row_in_cnt[1:0])
        2'd0: begin
            line_buffer0_in = {pixel_in,48'd0};
            line_buffer1_in = {pixel_in,48'd0};
            line_buffer2_in = {pixel_in,48'd0};
        end
        2'd1: begin
            line_buffer0_in = {line_buffer0[59:48],pixel_in,36'd0};
            line_buffer1_in = {line_buffer1[59:48],pixel_in,36'd0};
            line_buffer2_in = {line_buffer2[59:48],pixel_in,36'd0};
        end
        2'd2: begin
            line_buffer0_in = {line_buffer0[59:36],pixel_in,24'd0};
            line_buffer1_in = {line_buffer1[59:36],pixel_in,24'd0};
            line_buffer2_in = {line_buffer2[59:36],pixel_in,24'd0};
        end
        default: begin
            line_buffer0_in = 60'd0;
            line_buffer1_in = 60'd0;
            line_buffer2_in = 60'd0;
        end
    endcase
end

//----------------------------------
// Select column data
//----------------------------------
always @(*) begin
    case ({last2_DN_row,second_DN_row,first_DN_row})
        3'b001: begin
            line_buffer0_sel = line_buffer0_in;
            line_buffer1_sel = line_buffer1_in;
            line_buffer2_sel = line_buffer2_in;
        end
        3'b010: begin
            line_buffer0_sel = {sram_rdata_DN[47:12],pixel_in,12'd0};
            line_buffer1_sel = {sram_rdata_DN[47:12],pixel_in,12'd0};
            line_buffer2_sel = {sram_rdata_DN[47:12],pixel_in,12'd0};
        end
        3'b100: begin
            line_buffer0_sel = {sram_rdata_DN,12'd0};
            line_buffer1_sel = {sram_rdata_DN,12'd0};
            line_buffer2_sel = {sram_rdata_DN,12'd0};
        end
        default: begin
            line_buffer0_sel = {sram_rdata_DN,pixel_in};
            line_buffer1_sel = {sram_rdata_DN,pixel_in};
            line_buffer2_sel = {sram_rdata_DN,pixel_in};
        end
    endcase
end

//----------------------------------
// Three column registers 
//----------------------------------
always @(posedge clk) begin
    if (!rst_n)
        line_buffer0 <= 60'd0;
    else if (DN_received)
        line_buffer0 <= line_buffer1;
    else if (load_en && ((col_in_cnt == 11'b0) || col_DN_cnt != 11'b0))
        line_buffer0 <= line_buffer0_sel;
    else
        line_buffer0 <= line_buffer0;
end

always @(posedge clk) begin
    if (!rst_n)
        line_buffer1 <= 60'd0;
    else if (DN_received)
        line_buffer1 <= line_buffer2;
    else if (load_en && (col_in_cnt == 11'd1))
        line_buffer1 <= line_buffer1_sel;
    else
        line_buffer1 <= line_buffer1;
end

always @(posedge clk) begin
    if (!rst_n)
        line_buffer2 <= 60'd0;
    else if (DN_received)
        line_buffer2 <= 60'd0;
    else if (load_en && (col_in_cnt == 11'd2))
        line_buffer2 <= line_buffer2_sel;
    else
        line_buffer2 <= line_buffer2;
end

//----------------------------------
// External SRAM interface 
//----------------------------------
assign sram_addr_DN = DN_received ? col_DN_cnt : col_in_cnt; 
assign sram_wen_DN = ~DN_received;
assign sram_wdata_DN = (row_DN_cnt > 11'd1) ? line_buffer0[47:0] : line_buffer0[59:12];

//----------------------------------
// Vertical column to frontend
//----------------------------------
assign linebuffer = line_buffer0;

wire pixel_load_done;

assign pixel_load_done = load_en & ((row_in_cnt == 11'd2) | (~first_DN_row));

assign window_load_done = pixel_load_done & ((col_DN_cnt != 11'd0) | (col_in_cnt == 11'd2));

endmodule
