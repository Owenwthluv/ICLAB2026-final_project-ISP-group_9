//==============================================================================
// bilateral.v  --  5x5 bilateral denoise on Bayer   ** STUB **
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
//
// Placeholder so the top level compiles and simulates end to end.
// Now: 1-cycle register, data passes unchanged.
// TODO: 4 line buffers (off-chip SRAM port below) + 5x5 window (same scheme as demosaic.v), same-colour taps,
//       spatial weight x range-LUT weight, normalisation divider.
// Keep the port list (streaming: in_valid/in_data -> out_valid/out_data,
// raster order, gaps allowed, no back-pressure) when replacing this stub.
//==============================================================================
module bilateral (
    input               clk,
    input               s_rst_n,
    // image size (held during the frame)
    input      [10:0]   img_w,
    input      [10:0]   img_h,
    // stream in
    input               in_valid,
    input      [11:0]   in_data,
    // stream out
    output reg          out_valid,
    output reg [11:0]   out_data,
    // off-chip line buffer SRAM (two-port 1R1W, 1920 x 4 lanes x 12b, per-lane
    // write enable), same scheme as demosaic.v.
    // Not used by the stub: read parked at 0, never written.
    output     [10:0]   lb_raddr,
    input      [47:0]   lb_rdata,
    output     [10:0]   lb_waddr,
    output     [11:0]   lb_wdata,
    output     [3:0]    lb_wen
);

assign lb_raddr = 11'd0;
assign lb_waddr = 11'd0;
assign lb_wdata = 12'd0;
assign lb_wen   = 4'b1111;

wire [11:0] nxt = in_data;

always @(posedge clk) begin
    if (!s_rst_n) begin
        out_valid <= 1'b0;
        out_data  <= 12'd0;
    end
    else begin
        out_valid <= in_valid;
        if (in_valid) out_data <= nxt;
    end
end

endmodule
