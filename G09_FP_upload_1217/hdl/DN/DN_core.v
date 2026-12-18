module DN_core (
    input              clk,
    input              rst_n,
    input              en,
    input              win_valid,
    input              green_en,
    input      [299:0] window,
    output reg         out_valid,
    output reg [11:0]  pixel_out
);


//----------------------------------
// spatial weight
//----------------------------------
localparam [7:0] W_D0 = 8'd255,
                 W_D2 = 8'd164,
                 W_D4 = 8'd105,
                 W_D8 = 8'd43;
localparam [15:0] W_CENTER = W_D0 * 8'd255;


//----------------------------------
// same colour taps
//----------------------------------
wire [11:0] tap [0:12];

assign tap[0] = window[299:288];
assign tap[1] = window[179:168];
assign tap[2] = window[59:48];
assign tap[3] = window[275:264];
assign tap[4] = window[155:144];
assign tap[5] = window[35:24];
assign tap[6] = window[251:240];
assign tap[7] = window[131:120];
assign tap[8] = window[11:0];
assign tap[9] = window[227:216];
assign tap[10] = window[107:96];
assign tap[11] = window[203:192];
assign tap[12] = window[83:72];

wire [11:0] center = tap[4];


//----------------------------------
// range weight, 12 LUTs in parallel
//----------------------------------
wire [11:0] tap_dist  [0:12];
wire [7:0]  ws    [0:12];
wire [15:0] w_nxt [0:12];

genvar t;
generate
    for (t = 0; t < 13; t = t + 1) begin : G_TAP
        assign tap_dist[t] = (tap[t] > center) ? (tap[t] - center) : (center - tap[t]);
        if (t != 4) begin : G_LUT
            DN_LUT U_lut (.distance(tap_dist[t]), .Ws_LUT(ws[t]));
        end
        else begin : G_CEN
            assign ws[t] = 8'd255;
        end
    end
endgenerate

assign w_nxt[0] = W_D8 * ws[0];
assign w_nxt[1] = W_D4 * ws[1];
assign w_nxt[2] = W_D8 * ws[2];
assign w_nxt[3] = W_D4 * ws[3];
assign w_nxt[4]  = W_CENTER;
assign w_nxt[5] = W_D4 * ws[5];
assign w_nxt[6] = W_D8 * ws[6];
assign w_nxt[7] = W_D4 * ws[7];
assign w_nxt[8] = W_D8 * ws[8];
assign w_nxt[9] = green_en ? W_D2 * ws[9] : 16'd0;
assign w_nxt[10] = green_en ? W_D2 * ws[10] : 16'd0;
assign w_nxt[11] = green_en ? W_D2 * ws[11] : 16'd0;
assign w_nxt[12] = green_en ? W_D2 * ws[12] : 16'd0;


//----------------------------------
// stage 1: weights
//----------------------------------
reg [11:0] p1 [0:12];
reg [15:0] w1 [0:12];
reg        v1;
integer i;

always @(posedge clk) begin
    if (~rst_n) begin
        v1 <= 1'b0;
        for (i = 0; i < 13; i = i + 1) begin
            p1[i] <= 12'd0;
            w1[i] <= 16'd0;
        end
    end
    else if (en) begin
        v1 <= win_valid;
        for (i = 0; i < 13; i = i + 1) begin
            p1[i] <= tap[i];
            w1[i] <= w_nxt[i];
        end
    end
end


//----------------------------------
// stage 2: weight x pixel, weight sum
//----------------------------------
reg [27:0] m2 [0:12];
reg [19:0] den2;
reg        v2;
reg [19:0] den_sum;

always @(*) begin
    den_sum = 20'd0;
    for (i = 0; i < 13; i = i + 1)
        den_sum = den_sum + w1[i];
end

always @(posedge clk) begin
    if (~rst_n) begin
        v2   <= 1'b0;
        den2 <= 20'd0;
        for (i = 0; i < 13; i = i + 1)
            m2[i] <= 28'd0;
    end
    else if (en) begin
        v2   <= v1;
        den2 <= den_sum;
        for (i = 0; i < 13; i = i + 1)
            m2[i] <= w1[i] * p1[i];
    end
end


//----------------------------------
// stage 3: numerator sum, reciprocal LUT
//----------------------------------
reg [31:0] num_sum;
reg [2:0]  ks;
reg [7:0]  r_idx;
wire [11:0] recip;

always @(*) begin
    num_sum = 32'd0;
    for (i = 0; i < 13; i = i + 1)
        num_sum = num_sum + m2[i];
end

always @(*) begin
    if (den2[19])      begin ks = 3'd4; r_idx = den2[18:11]; end
    else if (den2[18]) begin ks = 3'd3; r_idx = den2[17:10]; end
    else if (den2[17]) begin ks = 3'd2; r_idx = den2[16:9];  end
    else if (den2[16]) begin ks = 3'd1; r_idx = den2[15:8];  end
    else               begin ks = 3'd0; r_idx = den2[14:7];  end
end

DN_recip_LUT U_recip (.idx(r_idx), .recip(recip));

reg [31:0] num3;
reg [11:0] recip3;
reg [2:0]  ks3;
reg        v3;

always @(posedge clk) begin
    if (~rst_n) begin
        v3     <= 1'b0;
        num3   <= 32'd0;
        recip3 <= 12'd0;
        ks3    <= 3'd0;
    end
    else if (en) begin
        v3     <= v2;
        num3   <= num_sum;
        recip3 <= recip;
        ks3    <= ks;
    end
end


//----------------------------------
// stage 4: numerator x reciprocal
//----------------------------------
reg [43:0] prod4;
reg [2:0]  ks4;
reg        v4;

always @(posedge clk) begin
    if (~rst_n) begin
        v4    <= 1'b0;
        prod4 <= 44'd0;
        ks4   <= 3'd0;
    end
    else if (en) begin
        v4    <= v3;
        prod4 <= num3 * recip3;
        ks4   <= ks3;
    end
end


//----------------------------------
// stage 5: shift back, round, saturate
//----------------------------------
wire [44:0] prod_rnd = {1'b0, prod4} + ({44'd0, 1'b1} << (5'd26 + ks4));
wire [17:0] q        = prod_rnd >> (5'd27 + ks4);

always @(posedge clk) begin
    if (~rst_n) begin
        out_valid <= 1'b0;
        pixel_out <= 12'd0;
    end
    else if (en) begin
        out_valid <= v4;
        pixel_out <= (q > 18'd4095) ? 12'd4095 : q[11:0];
    end
end

endmodule
