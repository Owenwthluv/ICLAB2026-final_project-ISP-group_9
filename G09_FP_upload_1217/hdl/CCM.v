module CCM (
    input  wire        clk,
    input  wire        rst_n,

    // Input Interface
    input  wire        in_valid,
    output wire        in_ready,
    input  wire        in_sof,

    input  wire [11:0] r_in,
    input  wire [11:0] g_in,
    input  wire [11:0] b_in,

    // Output Interface
    output reg         out_valid,
    input  wire        out_ready,
    output reg         out_sof,

    output reg  [11:0] r_out,
    output reg  [11:0] g_out,
    output reg  [11:0] b_out,

    // CCM Coefficients
    // Signed 16-bit, Fraction Length = 12
    input wire signed [15:0] c00,
    input wire signed [15:0] c01,
    input wire signed [15:0] c02,

    input wire signed [15:0] c10,
    input wire signed [15:0] c11,
    input wire signed [15:0] c12,

    input wire signed [15:0] c20,
    input wire signed [15:0] c21,
    input wire signed [15:0] c22
);

    // =========================================
    // Internal Signal Declaration
    // =========================================

    wire pipe_en;
    wire pixel_accept;

    // Unsigned RGB to Signed RGB
    wire signed [12:0] r_signed;
    wire signed [12:0] g_signed;
    wire signed [12:0] b_signed;

    // Valid Pipeline
    reg valid_s1;
    reg valid_s2;

    // SOF Pipeline
    reg sof_s1;
    reg sof_s2;

    // Stage 1: Product Registers
    reg signed [27:0] product_r0;
    reg signed [27:0] product_r1;
    reg signed [27:0] product_r2;

    reg signed [27:0] product_g0;
    reg signed [27:0] product_g1;
    reg signed [27:0] product_g2;

    reg signed [27:0] product_b0;
    reg signed [27:0] product_b1;
    reg signed [27:0] product_b2;

    // Stage 2: Sum Registers
    reg signed [29:0] sum_r;
    reg signed [29:0] sum_g;
    reg signed [29:0] sum_b;

    // Stage 3: Rounded Sum
    wire signed [29:0] sum_r_round;
    wire signed [29:0] sum_g_round;
    wire signed [29:0] sum_b_round;


    // =========================================
    // Handshake Control
    // =========================================

    assign pipe_en = !out_valid || out_ready;

    assign in_ready = pipe_en;

    assign pixel_accept = in_valid && in_ready;


    // =========================================
    // Signed Extension
    // =========================================

    assign r_signed = $signed({1'b0, r_in});
    assign g_signed = $signed({1'b0, g_in});
    assign b_signed = $signed({1'b0, b_in});


    // =========================================
    // Valid & SOF Pipeline
    // =========================================

    always @(posedge clk) begin
        if (!rst_n) begin
            valid_s1  <= 1'b0;
            valid_s2  <= 1'b0;
            out_valid <= 1'b0;

            sof_s1    <= 1'b0;
            sof_s2    <= 1'b0;
            out_sof   <= 1'b0;
        end
        else if (pipe_en) begin
            valid_s1  <= pixel_accept;
            valid_s2  <= valid_s1;
            out_valid <= valid_s2;

            sof_s1    <= in_sof && pixel_accept;
            sof_s2    <= sof_s1;
            out_sof   <= sof_s2;
        end
    end


    // =========================================
    // Stage 1: Signed Multiplication
    // =========================================

    always @(posedge clk) begin
        if (!rst_n) begin
            product_r0 <= 28'sd0;
            product_r1 <= 28'sd0;
            product_r2 <= 28'sd0;

            product_g0 <= 28'sd0;
            product_g1 <= 28'sd0;
            product_g2 <= 28'sd0;

            product_b0 <= 28'sd0;
            product_b1 <= 28'sd0;
            product_b2 <= 28'sd0;
        end
        else if (pipe_en) begin

            // R Channel
            product_r0 <= r_signed * c00;
            product_r1 <= g_signed * c01;
            product_r2 <= b_signed * c02;

            // G Channel
            product_g0 <= r_signed * c10;
            product_g1 <= g_signed * c11;
            product_g2 <= b_signed * c12;

            // B Channel
            product_b0 <= r_signed * c20;
            product_b1 <= g_signed * c21;
            product_b2 <= b_signed * c22;
        end
    end


    // =========================================
    // Stage 2: Signed Addition
    // =========================================

    always @(posedge clk) begin
        if (!rst_n) begin
            sum_r <= 30'sd0;
            sum_g <= 30'sd0;
            sum_b <= 30'sd0;
        end
        else if (pipe_en) begin
            sum_r <= product_r0
                   + product_r1
                   + product_r2;

            sum_g <= product_g0
                   + product_g1
                   + product_g2;

            sum_b <= product_b0
                   + product_b1
                   + product_b2;
        end
    end


    // =========================================
    // Stage 3: Fixed-point Rounding
    // =========================================

    assign sum_r_round = sum_r + 30'sd2048;
    assign sum_g_round = sum_g + 30'sd2048;
    assign sum_b_round = sum_b + 30'sd2048;


    // =========================================
    // Stage 3: Saturation & Output Register
    // =========================================

    always @(posedge clk) begin
        if (!rst_n) begin
            r_out <= 12'd0;
            g_out <= 12'd0;
            b_out <= 12'd0;
        end
        else if (pipe_en) begin

            // R Channel
            if (sum_r_round[29])
                r_out <= 12'd0;
            else if (|sum_r_round[28:24])
                r_out <= 12'd4095;
            else
                r_out <= sum_r_round[23:12];

            // G Channel
            if (sum_g_round[29])
                g_out <= 12'd0;
            else if (|sum_g_round[28:24])
                g_out <= 12'd4095;
            else
                g_out <= sum_g_round[23:12];

            // B Channel
            if (sum_b_round[29])
                b_out <= 12'd0;
            else if (|sum_b_round[28:24])
                b_out <= 12'd4095;
            else
                b_out <= sum_b_round[23:12];
        end
    end

endmodule