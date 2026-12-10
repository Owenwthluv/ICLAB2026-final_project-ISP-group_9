//==============================================================================
// cfg_regs.v  --  Configuration register file (valid/ready write port)
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
//
// A write happens on a rising clock edge when cfg_valid && cfg_ready.
// cfg_ready is driven by the top level (high only while the ISP is idle).
//
// Address map (10-bit word address, 32-bit data).  ** DRAFT, see docs **
//   0x000-0x003  BLC black level R, Gr, Gb, B      [11:0]
//   0x004        BLC digital gain                   [15:0]  (format TBD)
//   0x010-0x01F  Bilateral spatial weights          (reserved, TODO)
//   0x020-0x03F  Bilateral range-weight LUT         (reserved, TODO)
//   0x040        AWB control: bit0 = auto (1) / manual (0)
//   0x041-0x043  AWB manual gain R, G, B            [15:0]  (format TBD)
//   0x044-0x045  AWB stat thresholds low, high      [11:0]
//   0x050-0x058  CCM c00, c01, c02, c10 ... c22     [15:0] signed (format TBD)
//   0x100-0x140  Gamma LUT R (65 points)            (reserved, TODO)
//   0x180-0x1C0  Gamma LUT G (65 points)            (reserved, TODO)
//   0x200-0x240  Gamma LUT B (65 points)            (reserved, TODO)
// Writes to reserved addresses are accepted and ignored for now.
//==============================================================================
module cfg_regs (
    input              clk,
    input              s_rst_n,

    input              cfg_valid,
    input              cfg_ready,
    input      [9:0]   cfg_addr,
    input      [31:0]  cfg_wdata,

    // BLC
    output     [47:0]  blc_black,     // {B, Gb, Gr, R}
    output reg [15:0]  blc_gain,
    // AWB
    output reg         awb_auto,
    output     [47:0]  awb_gain,      // {B, G, R}
    output reg [11:0]  awb_th_low,
    output reg [11:0]  awb_th_high,
    // CCM
    output     [143:0] ccm_coef       // {c22, c21, ..., c00}
);

reg [11:0] black [0:3];
reg [15:0] gain  [0:2];
reg [15:0] ccm   [0:8];

wire wr = cfg_valid & cfg_ready;
integer i;

always @(posedge clk) begin
    if (!s_rst_n) begin
        for (i = 0; i < 4; i = i + 1) black[i] <= 12'd0;
        blc_gain    <= 16'h1000;          // 1.0 in U4.12 (placeholder)
        awb_auto    <= 1'b1;
        for (i = 0; i < 3; i = i + 1) gain[i] <= 16'h1000;
        awb_th_low  <= 12'd0;
        awb_th_high <= 12'hFFF;
        for (i = 0; i < 9; i = i + 1) ccm[i] <= ((i % 4) == 0) ? 16'h1000 : 16'h0000; // identity
    end
    else if (wr) begin
        case (cfg_addr) // synopsys parallel_case
            10'h000, 10'h001, 10'h002, 10'h003: black[cfg_addr[1:0]] <= cfg_wdata[11:0];
            10'h004:                            blc_gain             <= cfg_wdata[15:0];
            10'h040:                            awb_auto             <= cfg_wdata[0];
            10'h041:                            gain[0]              <= cfg_wdata[15:0];
            10'h042:                            gain[1]              <= cfg_wdata[15:0];
            10'h043:                            gain[2]              <= cfg_wdata[15:0];
            10'h044:                            awb_th_low           <= cfg_wdata[11:0];
            10'h045:                            awb_th_high          <= cfg_wdata[11:0];
            10'h050, 10'h051, 10'h052,
            10'h053, 10'h054, 10'h055,
            10'h056, 10'h057, 10'h058:          ccm[cfg_addr[3:0]]   <= cfg_wdata[15:0];
            default: ; // reserved / LUT regions: TODO
        endcase
    end
end

assign blc_black = {black[3], black[2], black[1], black[0]};
assign awb_gain  = {gain[2], gain[1], gain[0]};
assign ccm_coef  = {ccm[8], ccm[7], ccm[6], ccm[5], ccm[4], ccm[3], ccm[2], ccm[1], ccm[0]};

endmodule
