module DN_cal_core (
    input          clk,
    input          rst_n,
    input          cal_start,
    input  [155:0] window,
    input  [103:0] Wr,
    input  [103:0] Ws,
    input  [11:0]  quotient,
    input          div_done,

    output             div_start,
    output reg [31:0]  dividend,
    output reg [19:0]  divisor,
    output reg [11:0]  pixel_out,
    output             cal_finish
);


//----------------------------------
// Signal declaration 
//----------------------------------
localparam  S_IDLE   = 3'd0,
            S_MULT_1 = 3'd1,
            S_MULT_2 = 3'd2,
            S_ADD    = 3'd3,
            S_DIV    = 3'd4,
            S_DONE   = 3'd5;

reg [2:0] state, next_state;
reg [207:0] product1;
reg [363:0] product2;
reg [363:0] adder;
reg div_en_reg;
wire [31:0] sum;
wire mult1_en, mult2_en, add_en;
wire div_en, div_finish;


//----------------------------------
// FSM 
//----------------------------------
assign mult1_en = (state == S_MULT_1);
assign mult2_en = (state == S_MULT_2);
assign add_en = (state == S_ADD);
assign div_finish = (state == S_DIV) & div_done;
assign cal_finish = (state == S_DONE);

always @(*) begin
    case (state)
        S_IDLE: begin
            if (cal_start)
                next_state = S_MULT_1;
            else
                next_state = S_IDLE;
        end
        S_MULT_1: next_state = S_MULT_2;
        S_MULT_2: next_state = S_ADD;
        S_ADD:    next_state = S_DIV;
        S_DIV: begin
            if (div_finish)
                next_state = S_DONE;
            else
                next_state = S_DIV;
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
// Divider start one-pulse
//----------------------------------
assign div_en = (state == S_DIV);

always @(posedge clk) begin
    if (!rst_n)
        div_en_reg <= 1'b0;
    else
        div_en_reg <= div_en;
end

assign div_start = div_en & (~div_en_reg);

//----------------------------------
// First multiplication 
//----------------------------------
always @(posedge clk) begin
    if (!rst_n)
        product1 <= 208'd0;
    else if (mult1_en) begin
        product1[ 15:  0] <= Wr[  7:  0] * Ws[  7:  0];
        product1[ 31: 16] <= Wr[ 15:  8] * Ws[ 15:  8];
        product1[ 47: 32] <= Wr[ 23: 16] * Ws[ 23: 16];
        product1[ 63: 48] <= Wr[ 31: 24] * Ws[ 31: 24];
        product1[ 79: 64] <= Wr[ 39: 32] * Ws[ 39: 32];
        product1[ 95: 80] <= Wr[ 47: 40] * Ws[ 47: 40];
        product1[111: 96] <= Wr[ 55: 48] * Ws[ 55: 48];
        product1[127:112] <= Wr[ 63: 56] * Ws[ 63: 56];
        product1[143:128] <= Wr[ 71: 64] * Ws[ 71: 64];
        product1[159:144] <= Wr[ 79: 72] * Ws[ 79: 72];
        product1[175:160] <= Wr[ 87: 80] * Ws[ 87: 80];
        product1[191:176] <= Wr[ 95: 88] * Ws[ 95: 88];
        product1[207:192] <= Wr[103: 96] * Ws[103: 96];
    end
    else
        product1 <= product1;
end


//----------------------------------
// Second multiplication
//----------------------------------
always @(posedge clk) begin
    if (!rst_n)
        product2 <= 364'd0;
    else if (mult2_en) begin
        product2[ 27:  0] <= product1[ 15:  0] * window[ 11:  0];
        product2[ 55: 28] <= product1[ 31: 16] * window[ 23: 12];
        product2[ 83: 56] <= product1[ 47: 32] * window[ 35: 24];
        product2[111: 84] <= product1[ 63: 48] * window[ 47: 36];
        product2[139:112] <= product1[ 79: 64] * window[ 59: 48];
        product2[167:140] <= product1[ 95: 80] * window[ 71: 60];
        product2[195:168] <= product1[111: 96] * window[ 83: 72];
        product2[223:196] <= product1[127:112] * window[ 95: 84];
        product2[251:224] <= product1[143:128] * window[107: 96];
        product2[279:252] <= product1[159:144] * window[119:108];
        product2[307:280] <= product1[175:160] * window[131:120];
        product2[335:308] <= product1[191:176] * window[143:132];
        product2[363:336] <= product1[207:192] * window[155:144];
    end
    else
        product2 <= product2;
end


//----------------------------------
// Shared adder input MUX 
//----------------------------------
always @(*) begin
    case ({mult2_en, add_en})
        2'b10: begin
            adder[ 27:  0] = {12'd0, product1[ 15:  0]};
            adder[ 55: 28] = {12'd0, product1[ 31: 16]};
            adder[ 83: 56] = {12'd0, product1[ 47: 32]};
            adder[111: 84] = {12'd0, product1[ 63: 48]};
            adder[139:112] = {12'd0, product1[ 79: 64]};
            adder[167:140] = {12'd0, product1[ 95: 80]};
            adder[195:168] = {12'd0, product1[111: 96]};
            adder[223:196] = {12'd0, product1[127:112]};
            adder[251:224] = {12'd0, product1[143:128]};
            adder[279:252] = {12'd0, product1[159:144]};
            adder[307:280] = {12'd0, product1[175:160]};
            adder[335:308] = {12'd0, product1[191:176]};
            adder[363:336] = {12'd0, product1[207:192]};
        end
        2'b01: adder = product2;
        default: adder = 364'd0;
    endcase
end

//----------------------------------
// Shared sum: 13 unsigned 28-bit terms -> 32 bits.
// Explicit extension avoids intermediate truncation.
//----------------------------------
assign sum = {4'd0, adder[ 27:  0]} +
             {4'd0, adder[ 55: 28]} +
             {4'd0, adder[ 83: 56]} +
             {4'd0, adder[111: 84]} +
             {4'd0, adder[139:112]} +
             {4'd0, adder[167:140]} +
             {4'd0, adder[195:168]} +
             {4'd0, adder[223:196]} +
             {4'd0, adder[251:224]} +
             {4'd0, adder[279:252]} +
             {4'd0, adder[307:280]} +
             {4'd0, adder[335:308]} +
             {4'd0, adder[363:336]};

//----------------------------------
// Divider operands 
//----------------------------------
always @(posedge clk) begin
    if (!rst_n)
        divisor <= 20'd0;
    else if (mult2_en)
        divisor <= sum[19:0];
    else
        divisor <= divisor;
end

always @(posedge clk) begin
    if (!rst_n)
        dividend <= 32'd0;
    else if (add_en)
        dividend <= sum;
    else
        dividend <= dividend;
end

//----------------------------------
// Quotient capture 
//----------------------------------
always @(posedge clk) begin
    if (!rst_n)
        pixel_out <= 12'd0;
    else if (div_finish)
        pixel_out <= quotient;
    else
        pixel_out <= pixel_out;
end

endmodule
