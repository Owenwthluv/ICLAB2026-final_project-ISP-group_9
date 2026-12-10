//==============================================================================
// sram_2p_model.v  --  Behavioral two-port (1R1W) SRAM, simulation only
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
// Off-chip line buffer SRAM, one per window stage
//   Read : always enabled, QA <= mem[AA] at posedge CLK (1-cycle latency)
//   Write: WENB = 0 (active low), mem[AB] <= DB at posedge CLK
// The ISP never reads and writes the same address in one cycle.
//==============================================================================
module sram_2p_model #(
    parameter DATA_W = 48,
    parameter ADDR_W = 11,
    parameter DEPTH  = 1920
)(
    input                   CLK,
    // read port
    input      [ADDR_W-1:0] AA,
    output reg [DATA_W-1:0] QA,
    // write port
    input                   WENB,
    input      [ADDR_W-1:0] AB,
    input      [DATA_W-1:0] DB
);

reg [DATA_W-1:0] mem [0:DEPTH-1];

always @(posedge CLK) begin
    QA <= mem[AA];
    if (!WENB) mem[AB] <= DB;
end

endmodule
