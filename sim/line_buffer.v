//==============================================================================
// line_buffer.v  --  N-line buffer, one packed word per column
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
//==============================================================================
module line_buffer #(
    parameter DATA_W = 12,
    parameter LINES  = 4,
    parameter DEPTH  = 1920,
    parameter ADDR_W = 11
)(
    input                         clk,
    input                         we,
    input      [ADDR_W-1:0]       waddr,
    input      [ADDR_W-1:0]       raddr,
    input      [LINES*DATA_W-1:0] wdata,
    output reg [LINES*DATA_W-1:0] rdata
);

reg [LINES*DATA_W-1:0] mem [0:DEPTH-1];

always @(posedge clk ) begin
    rdata <= mem[raddr];
end


always @(posedge clk) begin
    if (we) mem[waddr] <= wdata;
end

endmodule
