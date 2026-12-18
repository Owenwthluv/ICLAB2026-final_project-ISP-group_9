//==============================================================================
// Configuration registers
//   0x000-0x003  BLC black level R, Gr, Gb, B   [11:0], default 256
//   0x050-0x058  CCM c00, c01, c02, c10 ... c22 [15:0] Q4.12, default identity
//==============================================================================
module cfg_regs (
    input              clk,
    input              s_rst_n,

    input              cfg_valid,
    input              cfg_ready,
    input      [9:0]   cfg_addr,
    input      [31:0]  cfg_wdata,

    output     [11:0]  bl_r, bl_gr, bl_gb, bl_b,
    output     [15:0]  c00, c01, c02,
    output     [15:0]  c10, c11, c12,
    output     [15:0]  c20, c21, c22
);

reg [11:0] black [0:3];
reg [15:0] ccm   [0:8];

wire wr = cfg_valid & cfg_ready;
integer i;

// black level
always @(posedge clk) begin
    if (!s_rst_n) begin
        for (i = 0; i < 4; i = i + 1) black[i] <= 12'd256;
    end
    else if (wr && (cfg_addr[9:2] == 8'h00)) begin
        black[cfg_addr[1:0]] <= cfg_wdata[11:0];
    end
end

// CCM
always @(posedge clk) begin
    if (!s_rst_n) begin
        for (i = 0; i < 9; i = i + 1) ccm[i] <= ((i % 4) == 0) ? 16'h1000 : 16'h0000;
    end
    else if (wr && (cfg_addr[9:4] == 6'h05) && (cfg_addr[3:0] <= 4'd8)) begin
        ccm[cfg_addr[3:0]] <= cfg_wdata[15:0];
    end
end

assign bl_r  = black[0];
assign bl_gr = black[1];
assign bl_gb = black[2];
assign bl_b  = black[3];

assign c00 = ccm[0];  assign c01 = ccm[1];  assign c02 = ccm[2];
assign c10 = ccm[3];  assign c11 = ccm[4];  assign c12 = ccm[5];
assign c20 = ccm[6];  assign c21 = ccm[7];  assign c22 = ccm[8];

endmodule
