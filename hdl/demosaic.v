//==============================================================================
// demosaic.v  --  Malvar-He-Cutler (MHC) high-quality linear demosaicing
//------------------------------------------------------------------------------
//==============================================================================
module demosaic #(
    parameter MAX_W = 1920,
    parameter DW    = 12
)(
    // global signal
    input               clk,
    input               s_rst_n,

    // image size (held during the frame)
    input      [10:0]   img_w,
    input      [10:0]   img_h,

    // input port (Bayer)
    input               in_valid,
    input      [DW-1:0] pixel,

    // output port (RGB)
    output reg          out_valid,
    output reg [DW-1:0] R_pixel,
    output reg [DW-1:0] G_pixel,
    output reg [DW-1:0] B_pixel,

    // off-chip line buffer SRAM (two-port 1R1W, MAX_W x 4*DW)
    output     [10:0]   lb_raddr,
    input      [4*DW-1:0] lb_rdata,
    output reg [10:0]   lb_waddr,
    output reg [DW-1:0] lb_wdata,
    output reg [3:0]    lb_wen
);

//------------------------------------------------------------------------------
// Control: input position counters, flush, centre position counters
//------------------------------------------------------------------------------
reg         started;
reg         finished;
reg  [10:0] in_row, in_col;
reg  [10:0] c_row,  c_col;
reg         c_en;

wire flush = (in_row >= img_h);
wire adv   = ~finished & (in_valid | (started & flush));

wire in_last_col = (in_col == img_w - 11'd1);
wire c_last_col  = (c_col  == img_w - 11'd1);
wire c_last_row  = (c_row  == img_h - 11'd1);

// the window produced by this advance has a valid centre
wire c_hit  = c_en | ((in_row == 11'd2) & (in_col == 11'd2));
wire c_last = c_hit & c_last_row & c_last_col;

always @(posedge clk) begin
    if (!s_rst_n) begin
        started  <= 1'b0;
        finished <= 1'b0;
        in_row   <= 11'd0;  in_col <= 11'd0;
        c_row    <= 11'd0;  c_col  <= 11'd0;
        c_en     <= 1'b0;
    end
    else if (adv) begin
        started <= 1'b1;
        // input position
        if (in_last_col) begin
            in_col <= 11'd0;
            in_row <= in_row + 11'd1;
        end
        else begin
            in_col <= in_col + 11'd1;
        end
        // centre position
        if (c_hit) begin
            c_en <= 1'b1;
            if (c_last_col) begin
                c_col <= 11'd0;
                c_row <= c_row + 11'd1;
            end
            else begin
                c_col <= c_col + 11'd1;
            end
        end
        if (c_last) finished <= 1'b1;
    end
end

//------------------------------------------------------------------------------
// Line buffer SRAM (off-chip, two-port, 1-cycle registered read)
//   4 lanes, lane L holds the input rows with (row mod 4) == L, so a read of
//   column c returns rows r-1 .. r-4 (rotated) and only the new pixel is
//   written: it replaces row r-4 in lane (r mod 4). Write data is 1 pixel.
//   - lb_rdata must hold mem[in_col] in the cycle where adv = 1. Because the
//     read is registered, the address of the NEXT column to consume is issued
//     one cycle ahead: next_col = adv ? in_col + 1 (wrap at img_w) : in_col.
//     When the stream stalls, the same address is simply read again.
//   - The write is registered (one cycle after adv), so the read of column
//     c+1 and the write of column c never hit the same address.
//------------------------------------------------------------------------------
wire [DW-1:0] pix_in = flush ? {DW{1'b0}} : pixel;
wire [1:0]    lane   = in_row[1:0];

assign lb_raddr = ~adv        ? in_col :
                  in_last_col ? 11'd0  : in_col + 11'd1;

always @(posedge clk) begin
    if (!s_rst_n) begin
        lb_wen   <= 4'b1111;
        lb_waddr <= 11'd0;
        lb_wdata <= {DW{1'b0}};
    end
    else begin
        lb_wen <= adv ? ~(4'b0001 << lane) : 4'b1111;
        if (adv) begin
            lb_waddr <= in_col;
            lb_wdata <= pix_in;
        end
    end
end

// lanes as array, then un-rotate: row r-k is in lane (r-k) mod 4
wire [DW-1:0] lb_lane [0:3];
assign lb_lane[0] = lb_rdata[  DW-1:   0];
assign lb_lane[1] = lb_rdata[2*DW-1:  DW];
assign lb_lane[2] = lb_rdata[3*DW-1:2*DW];
assign lb_lane[3] = lb_rdata[4*DW-1:3*DW];

// column entering the window: index 0 = top (row r-4) ... 4 = bottom (row r)
wire [DW-1:0] new_col [0:4];
assign new_col[4] = pix_in;
assign new_col[3] = lb_lane[lane - 2'd1];
assign new_col[2] = lb_lane[lane - 2'd2];
assign new_col[1] = lb_lane[lane - 2'd3];
assign new_col[0] = lb_lane[lane];

//------------------------------------------------------------------------------
// 5x5 window: win[k*5+j], k = row (0 top), j = column (0 left, 4 newest)
//------------------------------------------------------------------------------
reg  [DW-1:0] win [0:24];
reg           win_valid;
reg  [10:0]   win_row, win_col;
integer k, j;

always @(posedge clk) begin
    if (adv) begin
        for (k = 0; k < 5; k = k + 1) begin
            for (j = 0; j < 4; j = j + 1)
                win[k*5+j] <= win[k*5+j+1];
            win[k*5+4] <= new_col[k];
        end
    end
end

always @(posedge clk) begin
    if (!s_rst_n) begin
        win_valid <= 1'b0;
        win_row   <= 11'd0;
        win_col   <= 11'd0;
    end
    else begin
        win_valid <= adv & c_hit;
        if (adv & c_hit) begin
            win_row <= c_row;
            win_col <= c_col;
        end
    end
end

//------------------------------------------------------------------------------
// Mirror padding: choose which window row/column each tap really uses
//------------------------------------------------------------------------------
wire top0 = (win_row == 11'd0);
wire top1 = (win_row == 11'd1);
wire bot0 = (win_row == img_h - 11'd1);
wire bot1 = (win_row == img_h - 11'd2);
wire lft0 = (win_col == 11'd0);
wire lft1 = (win_col == 11'd1);
wire rgt0 = (win_col == img_w - 11'd1);
wire rgt1 = (win_col == img_w - 11'd2);

// row index for offsets -2, -1, +1, +2
wire [2:0] rm2 = top0 ? 3'd4 : (top1 ? 3'd2 : 3'd0);
wire [2:0] rm1 = top0 ? 3'd3 : 3'd1;
wire [2:0] rp1 = bot0 ? 3'd1 : 3'd3;
wire [2:0] rp2 = bot0 ? 3'd0 : (bot1 ? 3'd2 : 3'd4);
// column index for offsets -2, -1, +1, +2
wire [2:0] cm2 = lft0 ? 3'd4 : (lft1 ? 3'd2 : 3'd0);
wire [2:0] cm1 = lft0 ? 3'd3 : 3'd1;
wire [2:0] cp1 = rgt0 ? 3'd1 : 3'd3;
wire [2:0] cp2 = rgt0 ? 3'd0 : (rgt1 ? 3'd2 : 3'd4);

// the 13 taps used by the MHC kernels
wire [DW-1:0] tC  = win[2*5+2];
wire [DW-1:0] tN  = win[rm1*5+2];
wire [DW-1:0] tS  = win[rp1*5+2];
wire [DW-1:0] tW  = win[2*5+cm1];
wire [DW-1:0] tE  = win[2*5+cp1];
wire [DW-1:0] tN2 = win[rm2*5+2];
wire [DW-1:0] tS2 = win[rp2*5+2];
wire [DW-1:0] tW2 = win[2*5+cm2];
wire [DW-1:0] tE2 = win[2*5+cp2];
wire [DW-1:0] tNW = win[rm1*5+cm1];
wire [DW-1:0] tNE = win[rm1*5+cp1];
wire [DW-1:0] tSW = win[rp1*5+cm1];
wire [DW-1:0] tSE = win[rp1*5+cp1];

//------------------------------------------------------------------------------
// MHC kernels (signed, 20 bit is enough: max |x| < 2^17)
//------------------------------------------------------------------------------
wire signed [19:0] C   = {8'd0, tC};
wire signed [19:0] NS1 = {8'd0, tN}  + {8'd0, tS};
wire signed [19:0] WE1 = {8'd0, tW}  + {8'd0, tE};
wire signed [19:0] NS2 = {8'd0, tN2} + {8'd0, tS2};
wire signed [19:0] WE2 = {8'd0, tW2} + {8'd0, tE2};
wire signed [19:0] DG  = {8'd0, tNW} + {8'd0, tNE} + {8'd0, tSW} + {8'd0, tSE};

wire signed [19:0] k_g    = (C <<< 2) + ((NS1 + WE1) <<< 1) - (NS2 + WE2);
wire signed [19:0] k_row  = (C <<< 3) + (C <<< 1) + (WE1 <<< 3) - (WE2 <<< 1)
                          - (DG <<< 1) + NS2;
wire signed [19:0] k_col  = (C <<< 3) + (C <<< 1) + (NS1 <<< 3) - (NS2 <<< 1)
                          - (DG <<< 1) + WE2;
wire signed [19:0] k_diag = (C <<< 3) + (C <<< 2) + (DG <<< 2)
                          - ((NS2 + WE2) <<< 1) - (NS2 + WE2);

function [DW-1:0] rnd_clip;
    input signed [19:0] x;
    input               div16;
    reg   signed [19:0] y;
    begin
        y = div16 ? ((x + 20'sd8) >>> 4) : ((x + 20'sd4) >>> 3);
        if (y < 0)                    rnd_clip = {DW{1'b0}};
        else if (y > ((1 << DW) - 1)) rnd_clip = {DW{1'b1}};
        else                          rnd_clip = y[DW-1:0];
    end
endfunction

wire [DW-1:0] v_g    = rnd_clip(k_g,    1'b0);
wire [DW-1:0] v_row  = rnd_clip(k_row,  1'b1);
wire [DW-1:0] v_col  = rnd_clip(k_col,  1'b1);
wire [DW-1:0] v_diag = rnd_clip(k_diag, 1'b1);

//------------------------------------------------------------------------------
// Select by Bayer site (RGGB) and register the output
//------------------------------------------------------------------------------
wire [1:0] site = {win_row[0], win_col[0]};
reg  [DW-1:0] r_n, g_n, b_n;

always @(*) begin
    case (site)
        2'b00:   begin r_n = tC;     g_n = v_g; b_n = v_diag; end
        2'b01:   begin r_n = v_row;  g_n = tC;  b_n = v_col;  end
        2'b10:   begin r_n = v_col;  g_n = tC;  b_n = v_row;  end
        default: begin r_n = v_diag; g_n = v_g; b_n = tC;     end
    endcase
end

always @(posedge clk) begin
    if (!s_rst_n) begin
        out_valid  <= 1'b0;
        R_pixel    <= {DW{1'b0}};
        G_pixel    <= {DW{1'b0}};
        B_pixel    <= {DW{1'b0}};
    end
    else begin
        out_valid  <= win_valid;
        if (win_valid) begin
            R_pixel <= r_n;
            G_pixel <= g_n;
            B_pixel <= b_n;
        end
    end
end

endmodule
