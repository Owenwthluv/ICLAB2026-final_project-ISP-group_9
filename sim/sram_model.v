//==============================================================================
// sram_model.v  --  Behavioral single-port SRAM (simulation only)
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
//
// Controls are active low (foundry SRAM macro style):
//   CEN = 0, WEN = 0 : write, mem[A] <= D at posedge CLK
//   CEN = 0, WEN = 1 : read,  Q <= mem[A] at posedge CLK (1-cycle latency)
//   CEN = 1          : no access, Q holds its value
// Default depth = 1920*1080 words (one full-HD frame, 21-bit address).
//==============================================================================
module sram_model #(
    parameter DATA_W = 12,
    parameter ADDR_W = 21,
    parameter DEPTH  = 1920*1080
)(
    input                   CLK,
    input                   CEN,
    input                   WEN,
    input      [ADDR_W-1:0] A,
    input      [DATA_W-1:0] D,
    output reg [DATA_W-1:0] Q
);

reg [DATA_W-1:0] mem [0:DEPTH-1];

always @(posedge CLK) begin
    if (!CEN) begin
        if (!WEN) mem[A] <= D;
        else      Q      <= mem[A];
    end
end

endmodule
