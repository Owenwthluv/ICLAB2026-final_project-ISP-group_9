//==================================================
// DN_weight_gen.v - Verilog-2001
// Based on DN_weight_gen.pdf, pages 1-4.
// Naming follows the handwritten notes:
//   Wr = fixed spatial weights, Ws = range LUT weights.
//   Ws_LUT = external one-clock-latency range LUT output.
// Window packing follows DN_info_gen: LSB pixel first.
// Controller holds window and g_en stable from l_w_start
// through l_w_finish; only starts a transaction in S_IDLE.
// External LUT samples D at each rising edge and provides
// the corresponding Ws_LUT during the following cycle.
// Padded R/B slots 9..12 have both weights equal to zero.
//==================================================
module DN_weight_gen #(
    parameter W_D0 = 8'd255,
    parameter W_D2 = 8'd164,
    parameter W_D4 = 8'd105,
    parameter W_D8 = 8'd43
)(
    input          clk,
    input          rst_n,
    input  [155:0] window,
    input          g_en,
    input  [7:0]   Ws_LUT,
    input          l_w_start,

    output reg [103:0] Wr,
    output reg [103:0] Ws,
    output [11:0]  distance,
    output         l_w_finish
);

//----------------------------------
// Signal declaration (p.1-p.3)
//----------------------------------
localparam  S_IDLE = 2'd0,
            S_LOAD = 2'd1,
            S_DONE = 2'd2;

reg [1:0] state, next_state;
reg [3:0] weight_cnt;
reg [3:0] weight_cnt_reg;
reg load_en_reg;
wire load_en, load_done;
wire [3:0] last_weight_cnt;
wire [11:0] center_pixel, subtraction;
wire flip_en;
wire [103:0] Wr_r_b, Wr_g;

//----------------------------------
// FSM (p.1)
//----------------------------------
assign load_en = (state == S_LOAD);
assign l_w_finish = (state == S_DONE);
assign load_done = load_en & (weight_cnt == last_weight_cnt);

always @(*) begin
    case (state)
        S_IDLE: begin
            if (l_w_start)
                next_state = S_LOAD;
            else
                next_state = S_IDLE;
        end
        S_LOAD: begin
            if (load_done)
                next_state = S_DONE;
            else
                next_state = S_LOAD;
        end
        S_DONE: next_state = S_IDLE;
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
// Weight counter (p.2)
// R/B issues indices 0..8, G issues indices 0..12.
// Count 9 or 13 is a drain cycle, NOT a LUT request.
// This lets the final LUT result be stored before DONE.
//----------------------------------
assign last_weight_cnt = g_en ? 4'd12 : 4'd8;

always @(posedge clk) begin
    if (!rst_n)
        weight_cnt <= 4'd0;
    else if (load_en) begin
        if (load_done)
            weight_cnt <= 4'd0;
        else
            weight_cnt <= weight_cnt + 1'b1;
    end
    else
        weight_cnt <= weight_cnt;
end


//----------------------------------
// Absolute pixel difference (p.2-p.3)
// Indexed part-select is legal in Verilog-2001.
// Guard the drain cycle to avoid an out-of-range read.
//----------------------------------
assign center_pixel = g_en ? window[83:72] : window[59:48];
assign subtraction = window[12 * weight_cnt +: 12];
assign flip_en = (subtraction > center_pixel);
assign distance = flip_en ? (subtraction - center_pixel) : (center_pixel - subtraction);


//----------------------------------
// Fixed spatial weights (p.3, unfinished MUX inputs)
// W_Dn corresponds to squared spatial distance n.
// Order is MSB to LSB, matching DN_info_gen packing.
//----------------------------------
assign Wr_r_b = {
    32'd0,
    W_D8, W_D4, W_D8,
    W_D4, W_D0, W_D4,
    W_D8, W_D4, W_D8
};

assign Wr_g = {
    W_D8, W_D4, W_D8,
    W_D2, W_D2,
    W_D4, W_D0, W_D4,
    W_D2, W_D2,
    W_D8, W_D4, W_D8
};

always @(posedge clk) begin
    if (!rst_n)
        Wr <= 104'd0;
    else if (load_en)
        Wr <= g_en ? Wr_g : Wr_r_b;
    else
        Wr <= Wr;
end

//----------------------------------
// Match external LUT latency (p.3-p.4)
// Delay request valid and destination index one clock.
// Do not delay the flush cycle as a valid request.
//----------------------------------
always @(posedge clk) begin
    if (!rst_n) begin
        load_en_reg <= 1'b0;
        weight_cnt_reg <= 4'd0;
    end
    else begin
        load_en_reg <= load_en;
        weight_cnt_reg <= weight_cnt;
    end
end

//----------------------------------
// Store LUT results (p.3)
// Clear at each new transaction to remove stale G weights
// when the following transaction is R/B.
//----------------------------------
always @(posedge clk) begin
    if (!rst_n)
        Ws <= 104'd0;
    else if ((state == S_IDLE) & l_w_start)
        Ws <= 104'd0;
    else if (load_en_reg)
        Ws[8 * weight_cnt_reg +: 8] <= Ws_LUT;
    else
        Ws <= Ws;
end

endmodule
