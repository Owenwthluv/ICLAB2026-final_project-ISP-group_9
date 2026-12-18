module GAMMA (
    input wire clk, rst_n,
    input wire in_valid,
    output wire in_ready,
    input wire in_sof,
    input wire [11:0] r_in, g_in, b_in,
    output reg out_valid,
    input wire out_ready,
    output reg out_sof,
    output reg [7:0] r_out, g_out, b_out
);
    wire pipe_en, pixel_accept;
    reg valid_s1, valid_s2, sof_s1, sof_s2;
    assign pipe_en = !out_valid || out_ready;
    assign in_ready = pipe_en;
    assign pixel_accept = in_valid && in_ready;

    wire [11:0] y0_r;
    wire [9:0] delta_y_r;
    reg [11:0] y0_r_s1, y0_r_s2;
    reg [9:0] delta_y_r_s1;
    reg [5:0] offset_r_s1;
    reg [15:0] product_r;
    wire [17:0] sum_r;
    GAMMA_LUT u_lut_r (.index(r_in[11:6]), .y0(y0_r), .delta_y(delta_y_r));
    assign sum_r = {y0_r_s2, 6'b0} + {2'b0, product_r} + 18'd512;

    wire [11:0] y0_g;
    wire [9:0] delta_y_g;
    reg [11:0] y0_g_s1, y0_g_s2;
    reg [9:0] delta_y_g_s1;
    reg [5:0] offset_g_s1;
    reg [15:0] product_g;
    wire [17:0] sum_g;
    GAMMA_LUT u_lut_g (.index(g_in[11:6]), .y0(y0_g), .delta_y(delta_y_g));
    assign sum_g = {y0_g_s2, 6'b0} + {2'b0, product_g} + 18'd512;

    wire [11:0] y0_b;
    wire [9:0] delta_y_b;
    reg [11:0] y0_b_s1, y0_b_s2;
    reg [9:0] delta_y_b_s1;
    reg [5:0] offset_b_s1;
    reg [15:0] product_b;
    wire [17:0] sum_b;
    GAMMA_LUT u_lut_b (.index(b_in[11:6]), .y0(y0_b), .delta_y(delta_y_b));
    assign sum_b = {y0_b_s2, 6'b0} + {2'b0, product_b} + 18'd512;

    // Valid and SOF pipeline
    always @(posedge clk) begin
        if (!rst_n) begin
            valid_s1 <= 1'b0;
            valid_s2 <= 1'b0;
            out_valid <= 1'b0;
            sof_s1 <= 1'b0;
            sof_s2 <= 1'b0;
            out_sof <= 1'b0;
        end else if (pipe_en) begin
            valid_s1 <= pixel_accept;
            valid_s2 <= valid_s1;
            out_valid <= valid_s2;
            sof_s1 <= in_sof && pixel_accept;
            sof_s2 <= sof_s1;
            out_sof <= sof_s2;
        end
    end

    // Stage 1
    always @(posedge clk) begin
        if (!rst_n) begin
            y0_r_s1 <= 12'd0;
            delta_y_r_s1 <= 10'd0;
            offset_r_s1 <= 6'd0;
            y0_g_s1 <= 12'd0;
            delta_y_g_s1 <= 10'd0;
            offset_g_s1 <= 6'd0;
            y0_b_s1 <= 12'd0;
            delta_y_b_s1 <= 10'd0;
            offset_b_s1 <= 6'd0;
        end else if (pipe_en) begin
            y0_r_s1 <= y0_r;
            delta_y_r_s1 <= delta_y_r;
            offset_r_s1 <= r_in[5:0];
            y0_g_s1 <= y0_g;
            delta_y_g_s1 <= delta_y_g;
            offset_g_s1 <= g_in[5:0];
            y0_b_s1 <= y0_b;
            delta_y_b_s1 <= delta_y_b;
            offset_b_s1 <= b_in[5:0];
        end
    end

    // Stage 2
    always @(posedge clk) begin
        if (!rst_n) begin
            y0_r_s2 <= 12'd0;
            product_r <= 16'd0;
            y0_g_s2 <= 12'd0;
            product_g <= 16'd0;
            y0_b_s2 <= 12'd0;
            product_b <= 16'd0;
        end else if (pipe_en) begin
            y0_r_s2 <= y0_r_s1;
            product_r <= delta_y_r_s1 * offset_r_s1;
            y0_g_s2 <= y0_g_s1;
            product_g <= delta_y_g_s1 * offset_g_s1;
            y0_b_s2 <= y0_b_s1;
            product_b <= delta_y_b_s1 * offset_b_s1;
        end
    end

    // Stage 3
    always @(posedge clk) begin
        if (!rst_n) begin
            r_out <= 8'd0;
            g_out <= 8'd0;
            b_out <= 8'd0;
        end else if (pipe_en) begin
            r_out <= sum_r[17:10];
            g_out <= sum_g[17:10];
            b_out <= sum_b[17:10];
        end
    end

endmodule
