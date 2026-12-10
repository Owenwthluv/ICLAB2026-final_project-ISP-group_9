//==============================================================================
// blc.v  --  Black level correction   ** STUB **
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
//
// Placeholder so the top level compiles and simulates end to end.
// Now: 1-cycle register, data passes unchanged.
// TODO: out = clip(in - black[site]) (* gain), site from row/col parity (RGGB).
// Keep the port list (streaming: in_valid/in_data -> out_valid/out_data,
// raster order, gaps allowed, no back-pressure) when replacing this stub.
//==============================================================================
module blc (
    input               clk,
    input               s_rst_n,        // per-frame core reset (sync, active low)
    // image size (held during the frame)
    input      [10:0]   img_w,
    input      [10:0]   img_h,
    // configuration (from cfg_regs)
    input      [47:0] cfg_black,      // {B, Gb, Gr, R} black levels, 12 bit each
    input      [15:0] cfg_gain,       // digital gain (format TBD)
    // stream in
    input               in_valid,
    input      [11:0]   in_data,
    // stream out
    output reg          out_valid,
    output reg [11:0]   out_data
);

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
