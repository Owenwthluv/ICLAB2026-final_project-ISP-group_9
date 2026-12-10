module divider (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        div_r,
    input  wire        div_b,

    input  wire [32:0] acc_r,
    input  wire [32:0] acc_g,
    input  wire [32:0] acc_b,

    input  wire [15:0] r_gain,
    input  wire [15:0] b_gain,

    output wire        div_done,
    output reg  [15:0] r_gain_cal,
    output reg  [15:0] b_gain_cal
);

//==================================================
// Declaration
//==================================================

localparam DIV_IDLE  = 2'd0;
localparam DIV_START = 2'd1;
localparam DIV_DONE  = 2'd2;

reg [1:0] div_state;
reg [1:0] div_next_state;

reg [5:0]  cnt;
reg [77:0] rem_quo;

wire [44:0] dividend;
wire [32:0] divisor;
wire [33:0] minus_result;

wire [15:0] gain_sat;


//==================================================
// Dividend & Divisor Selection
//==================================================

assign dividend = {acc_g, 12'b0};

assign divisor = div_r ? acc_r : acc_b;


//==================================================
// Divider FSM
//==================================================

always @(posedge clk) begin
    if (!rst_n)
        div_state <= DIV_IDLE;
    else
        div_state <= div_next_state;
end

always @(*) begin
    div_next_state = div_state;

    case (div_state)

        DIV_IDLE: begin
            if ((div_r && acc_r == 33'd0) ||
                (div_b && acc_b == 33'd0))
                div_next_state = DIV_DONE;

            else if ((div_r && acc_r != 33'd0) ||
                     (div_b && acc_b != 33'd0))
                div_next_state = DIV_START;
        end

        DIV_START: begin
            if (cnt == 6'd45)
                div_next_state = DIV_DONE;
        end

        DIV_DONE: begin
            div_next_state = DIV_IDLE;
        end

        default: begin
            div_next_state = DIV_IDLE;
        end

    endcase
end

assign div_done = (div_state == DIV_DONE);


//==================================================
// Divider Counter
//==================================================

always @(posedge clk) begin
    if (!rst_n)
        cnt <= 6'd0;
    else if (div_state == DIV_START &&
             cnt != 6'd45)
        cnt <= cnt + 6'd1;
    else
        cnt <= 6'd0;
end


//==================================================
// Subtractor
//==================================================

assign minus_result = rem_quo[77:44] -
                      {1'b0, divisor};


//==================================================
// Remainder / Quotient Register
//==================================================

always @(posedge clk) begin
    if (!rst_n)
        rem_quo <= 78'd0;

    else if (div_state == DIV_START) begin

        if (cnt == 6'd0)
            rem_quo <= {33'b0, dividend};

        else if (minus_result[33])
            rem_quo <= {rem_quo[76:0], 1'b0};

        else
            rem_quo <= {minus_result[32:0],
                        rem_quo[43:0], 1'b1};

    end
end


//==================================================
// Gain Saturation
//==================================================

assign gain_sat = (rem_quo[44:16] != 29'd0) ?
                  16'hFFFF :
                  rem_quo[15:0];


//==================================================
// R Gain Calculation Register
//==================================================

always @(posedge clk) begin
    if (!rst_n)
        r_gain_cal <= 16'h1000;

    else if (div_state == DIV_DONE && div_r) begin

        if (divisor == 33'd0)
            r_gain_cal <= r_gain;
        else
            r_gain_cal <= gain_sat;

    end
end


//==================================================
// B Gain Calculation Register
//==================================================

always @(posedge clk) begin
    if (!rst_n)
        b_gain_cal <= 16'h1000;

    else if (div_state == DIV_DONE && div_b) begin

        if (divisor == 33'd0)
            b_gain_cal <= b_gain;
        else
            b_gain_cal <= gain_sat;

    end
end

endmodule
