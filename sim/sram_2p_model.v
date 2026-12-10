//==============================================================================
// sram_2p_model.v  --  Behavioral two-port (1R1W) SRAM with per-lane write
//                      enable, simulation only
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
// Models one off-chip line-buffer SRAM (one per window stage):
//   word = LANES x LANE_W bits (default 4 x 12 = 48), DEPTH words
//   Read port : always enabled, QA <= mem[AA] at posedge CLK (1-cycle latency)
//   Write port: WENB[l] = 0 -> lane l of mem[AB] <= DB at posedge CLK
//               (active low, the same LANE_W-bit DB goes to every enabled lane)
// The ISP never reads and writes the same address in one cycle.
//==============================================================================
module sram_2p_model #(
    parameter LANE_W = 12,
    parameter LANES  = 4,
    parameter ADDR_W = 11,
    parameter DEPTH  = 1920
)(
    input                         CLK,
    // read port
    input      [ADDR_W-1:0]       AA,
    output reg [LANES*LANE_W-1:0] QA,
    // write port
    input      [LANES-1:0]        WENB,
    input      [ADDR_W-1:0]       AB,
    input      [LANE_W-1:0]       DB
);

reg [LANES*LANE_W-1:0] mem [0:DEPTH-1];
integer l;

always @(posedge CLK) begin
    QA <= mem[AA];
    for (l = 0; l < LANES; l = l + 1)
        if (!WENB[l]) mem[AB][l*LANE_W +: LANE_W] <= DB;
end

endmodule
