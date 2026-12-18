module AWB (
    input  wire        clk,
    input  wire        rst_n,

    // Input Interface
    input  wire [11:0] r_in,
    input  wire [11:0] g_in,
    input  wire [11:0] b_in,
    input  wire        in_valid,
    output wire        in_ready,
    input  wire        in_sof,
    input  wire [2:0]  img_size,

    // Output Interface
    output reg  [11:0] r_out,
    output reg  [11:0] g_out,
    output reg  [11:0] b_out,
    output reg         out_valid,
    input  wire        out_ready,
    output reg         out_sof
);

//==================================================
// Parameter Declaration
//==================================================

localparam COLLECT     = 2'd0;
localparam DIV_R       = 2'd1;
localparam DIV_B       = 2'd2;
localparam GAIN_UPDATE = 2'd3;

//==================================================
// Signal Declaration
//==================================================

// FSM
reg [1:0] state;
reg [1:0] next_state;

// Pixel Counter
reg  [20:0] pixel_num;
reg  [20:0] pixel_cnt;

// Handshake Control
wire pipe_en;
wire pixel_accept;
wire pixel_valid;
wire frame_end;

// RGB Accumulator
reg  [32:0] acc_r;
reg  [32:0] acc_g;
reg  [32:0] acc_b;

wire [11:0] selected_r;
wire [11:0] selected_g;
wire [11:0] selected_b;

// Gain Register (Unsigned Q4.12)
reg [15:0] r_gain;
reg [15:0] b_gain;

// Divider Interface (TODO)
wire        div_done;
wire [15:0] r_gain_cal;
wire [15:0] b_gain_cal;

// Pipeline Stage 1
reg [27:0] product_r;
reg [27:0] product_b;
reg [11:0] g_in1;

reg in_valid1;
reg in_sof1;

//==================================================
// Handshake Control
//==================================================

assign pipe_en = (!out_valid) || out_ready;

assign in_ready = pipe_en && (state == COLLECT);

assign pixel_accept = in_valid && in_ready;

//==================================================
// Image Size Decoder
//==================================================

always @(*) begin
    case (img_size)
        3'b000: pixel_num = 21'd65536;
        3'b001: pixel_num = 21'd262144;
        3'b010: pixel_num = 21'd307200;
        3'b011: pixel_num = 21'd921600;
        3'b100: pixel_num = 21'd2073600;
        default: pixel_num = 21'd0;
    endcase
end

//==================================================
// Pixel Counter
//==================================================

assign frame_end = pixel_accept &&
                   (pixel_cnt == pixel_num - 21'd1);

always @(posedge clk) begin
    if (!rst_n)
        pixel_cnt <= 21'd0;
    else if (pixel_accept) begin
        if (frame_end)
            pixel_cnt <= 21'd0;
        else
            pixel_cnt <= pixel_cnt + 21'd1;
    end
    else pixel_cnt <= pixel_cnt;
end

//==================================================
// FSM - State Register
//==================================================

always @(posedge clk) begin
    if (!rst_n)
        state <= COLLECT;
    else
        state <= next_state;
end

//==================================================
// FSM - Next State Logic
//==================================================

always @(*) begin
    next_state = state;

    case (state)

        COLLECT: begin
            if (frame_end)
                next_state = DIV_R;
        end

        DIV_R: begin
            if (div_done)
                next_state = DIV_B;
        end

        DIV_B: begin
            if (div_done)
                next_state = GAIN_UPDATE;
        end

        GAIN_UPDATE: begin
            next_state = COLLECT;
        end

        default: begin
            next_state = COLLECT;
        end

    endcase
end

//==================================================
// Pixel Selection
//==================================================

assign pixel_valid =
       (r_in >= 12'd64) && (r_in <= 12'd4000)
    && (g_in >= 12'd64) && (g_in <= 12'd4000)
    && (b_in >= 12'd64) && (b_in <= 12'd4000);

assign selected_r = pixel_valid ? r_in : 12'd0;
assign selected_g = pixel_valid ? g_in : 12'd0;
assign selected_b = pixel_valid ? b_in : 12'd0;

//==================================================
// RGB Accumulator
//==================================================

always @(posedge clk) begin
    if (!rst_n) begin
        acc_r <= 33'd0;
        acc_g <= 33'd0;
        acc_b <= 33'd0;
    end
    else if (pixel_accept) begin
        if (in_sof) begin
            acc_r <= {21'd0, selected_r};
            acc_g <= {21'd0, selected_g};
            acc_b <= {21'd0, selected_b};
        end
        else begin
            acc_r <= acc_r + selected_r;
            acc_g <= acc_g + selected_g;
            acc_b <= acc_b + selected_b;
        end
    end
end

//==================================================
// Sequential Divider
//==================================================

divider u_divider (
    .clk        (clk),
    .rst_n      (rst_n),

    .div_r      (state == DIV_R),
    .div_b      (state == DIV_B),

    .acc_r      (acc_r),
    .acc_g      (acc_g),
    .acc_b      (acc_b),

    .r_gain     (r_gain),
    .b_gain     (b_gain),

    .div_done   (div_done),
    .r_gain_cal (r_gain_cal),
    .b_gain_cal (b_gain_cal)
);

//==================================================
// Gain Register
//==================================================

always @(posedge clk) begin
    if (!rst_n) begin
        r_gain <= 16'h1000;
        b_gain <= 16'h1000;
    end
    else if (state == GAIN_UPDATE) begin
        r_gain <= r_gain_cal;
        b_gain <= b_gain_cal;
    end
    else begin
        r_gain <= r_gain;
        b_gain <= b_gain;
    end
end

//==================================================
// Data Pipeline - Stage 1
// Multiplication
//==================================================

always @(posedge clk) begin
    if (!rst_n) begin
        product_r <= 28'd0;
        product_b <= 28'd0;
        g_in1     <= 12'd0;
    end
    else if (pipe_en) begin
        product_r <= r_in * r_gain;
        product_b <= b_in * b_gain;
        g_in1     <= g_in;
    end
end

//==================================================
// Data Pipeline - Stage 2
// Right Shift & Saturation
//==================================================

always @(posedge clk) begin
    if (!rst_n) begin
        r_out <= 12'd0;
        g_out <= 12'd0;
        b_out <= 12'd0;
    end
    else if (pipe_en) begin

        // Red Channel
        if (product_r[27:24] == 4'd0)
            r_out <= product_r[23:12];
        else
            r_out <= 12'd4095;

        // Green Channel
        g_out <= g_in1;

        // Blue Channel
        if (product_b[27:24] == 4'd0)
            b_out <= product_b[23:12];
        else
            b_out <= 12'd4095;

    end
end

//==================================================
// Valid Pipeline
//==================================================

always @(posedge clk) begin
    if (!rst_n) begin
        in_valid1 <= 1'b0;
        out_valid <= 1'b0;
    end
    else if (pipe_en) begin
        in_valid1 <= pixel_accept;
        out_valid <= in_valid1;
    end
end

//==================================================
// SOF Pipeline
//==================================================

always @(posedge clk) begin
    if (!rst_n) begin
        in_sof1 <= 1'b0;
        out_sof <= 1'b0;
    end
    else if (pipe_en) begin
        in_sof1 <= in_sof && pixel_accept;
        out_sof <= in_sof1;
    end
end

endmodule
