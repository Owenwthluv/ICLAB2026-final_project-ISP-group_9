//==================================================
// DN_divider.v - Verilog-2001
// Unsigned restoring (shift/subtract) divider.
// 32-bit dividend / 20-bit divisor -> 12-bit quotient.
// div_start is sampled in DIV_IDLE only.
// quotient is valid throughout DIV_DONE (div_done = 1).
// Divide by zero returns 0; overflow saturates to 4095.
//==================================================
module DN_divider (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        div_start,
    input  wire [31:0] dividend,
    input  wire [19:0] divisor,

    output wire        div_done,
    output wire [11:0] quotient
);

//==================================================
// Declaration
//==================================================
localparam DIV_IDLE  = 2'd0,
           DIV_START = 2'd1,
           DIV_DONE  = 2'd2;

reg [1:0] div_state, div_next_state;
reg [4:0] cnt;
reg [51:0] rem_quo;
reg [19:0] divisor_reg;
wire [20:0] minus_result;
wire start_en;

assign start_en = (div_state == DIV_IDLE) & div_start;

//==================================================
// Divider FSM
//==================================================
always @(*) begin
    div_next_state = div_state;
    case (div_state)
        DIV_IDLE: begin
            if (div_start) begin
                if (divisor == 20'd0)
                    div_next_state = DIV_DONE;
                else
                    div_next_state = DIV_START;
            end
        end
        DIV_START: begin
            if (cnt == 5'd31)
                div_next_state = DIV_DONE;
        end
        DIV_DONE: div_next_state = DIV_IDLE;
        default:  div_next_state = DIV_IDLE;
    endcase
end

always @(posedge clk) begin
    if (!rst_n)
        div_state <= DIV_IDLE;
    else
        div_state <= div_next_state;
end

assign div_done = (div_state == DIV_DONE);

//==================================================
// Divider Counter: 32 iterations, cnt = 0..31
//==================================================
always @(posedge clk) begin
    if (!rst_n)
        cnt <= 5'd0;
    else if ((div_state == DIV_START) & (cnt != 5'd31))
        cnt <= cnt + 1'b1;
    else
        cnt <= 5'd0;
end

//==================================================
// Latch divisor at the same edge as dividend
//==================================================
always @(posedge clk) begin
    if (!rst_n)
        divisor_reg <= 20'd0;
    else if (start_en)
        divisor_reg <= divisor;
    else
        divisor_reg <= divisor_reg;
end

//==================================================
// Subtractor: shifted remainder (21 bits) - divisor
// The MSB indicates underflow for a valid iteration.
//==================================================
assign minus_result = rem_quo[51:31] - {1'b0, divisor_reg};

//==================================================
// Remainder / Quotient Register
// Initial layout: {20-bit zero, 32-bit dividend}.
// Each iteration shifts left and appends one quotient bit.
// Final layout: {20-bit remainder, 32-bit quotient}.
//==================================================
always @(posedge clk) begin
    if (!rst_n)
        rem_quo <= 52'd0;
    else if (start_en) begin
        if (divisor == 20'd0)
            rem_quo <= 52'd0;
        else
            rem_quo <= {20'd0, dividend};
    end
    else if (div_state == DIV_START) begin
        if (minus_result[20])
            rem_quo <= {rem_quo[50:0], 1'b0};
        else
            rem_quo <= {minus_result[19:0], rem_quo[30:0], 1'b1};
    end
    else
        rem_quo <= rem_quo;
end

//==================================================
// Quotient Output
// Full quotient is rem_quo[31:0] after 32 iterations.
// Saturate only if it exceeds the 12-bit pixel range.
//==================================================
assign quotient = (divisor_reg == 20'd0) ? 12'd0 :
                  (rem_quo[31:12] != 20'd0) ? 12'hFFF :
                  rem_quo[11:0];

endmodule
