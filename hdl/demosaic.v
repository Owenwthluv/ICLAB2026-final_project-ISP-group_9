module demosaic #(
    parameter MAX_W = 1920,
    parameter DW    = 12
)(
    // global signal
    input               clk,
    input               s_rst_n,

    // frame control
    input      [2:0]    img_size,

    // previous stage streaming pixel interface
    input               in_valid,
    output reg          in_ready,
    input               in_sof,
    input      [DW-1:0] pixel,

    // line buffer interface
    output reg [10:0]   lb_raddr,
    output reg [10:0]   lb_waddr,
    output reg [47:0]   lb_wdata,
    output reg          lb_wen,
    input      [47:0]   lb_rdata,

    // next stage streaming pixel interface
    input               out_ready,
    output reg          out_valid,
    output              out_sof,
    output reg [DW-1:0] R_pixel,
    output reg [DW-1:0] G_pixel,
    output reg [DW-1:0] B_pixel
);
integer i;
localparam IDLE = 2'd0, LOAD = 2'd1, DEMOSAIC = 2'd2;

// image size decoding
wire [10:0] img_h, img_w;

img_size_dec U_img_dec(.img_code(img_size), .height(img_h), .width(img_w));

// window valid / position
reg        win_valid;
reg [10:0] win_row, win_col;

// counter signal
reg [10:0] col_cnt, row_cnt;
reg [10:0] cen_col, cen_row;

// state register && state control signal
reg [1:0] state, nxt_state;
reg loading;
reg adv;
reg cen_enable;

wire col_last   = (col_cnt == img_w - 11'd1);
wire data_ready = (row_cnt == 11'd2) && (col_cnt == 11'd1);
wire finished   = (cen_col == img_w - 11'd1) && (cen_row == img_h - 11'd1);

// stall
wire stall = (loading && !in_valid) || !out_ready;

// input wiring
wire [DW-1:0]       pix_in   = loading ? pixel : {DW{1'b0}};
wire [DW*5 - 1 : 0] data_org = {lb_rdata[DW*4 - 1 : 0], pix_in};

// 5x5 window
reg [DW*5 - 1 : 0] window [0:4];

// state flow
always @(posedge clk) begin
    if (!s_rst_n) state <= IDLE;
    else          state <= nxt_state;
end

always @(*) begin
    case (state)
        IDLE:     nxt_state = in_valid            ? LOAD     : IDLE;
        LOAD:     nxt_state = (data_ready && adv) ? DEMOSAIC : LOAD;
        DEMOSAIC: nxt_state = (finished && adv)   ? IDLE     : DEMOSAIC;
        default:  nxt_state = IDLE;
    endcase
end

// controller
always @(*) begin
    adv        = 1'b0;
    cen_enable = 1'b0;
    in_ready   = 1'b0;
    loading    = 1'b0;
    case (state)
        LOAD: begin
            loading    = 1'b1;
            adv        = in_valid;
            in_ready   = 1'b1;
        end
        DEMOSAIC: begin
            loading    = (row_cnt < img_h);
            adv        = !stall;
            cen_enable = !stall;
            in_ready   = loading && out_ready;
        end
        default: begin
            adv        = 1'b0;
        end
    endcase
end

// counter updating
always @(posedge clk) begin
    if (!s_rst_n || state == IDLE) begin
        row_cnt <= 11'd0;
        col_cnt <= 11'd0;
        cen_col <= 11'd0;
        cen_row <= 11'd0;
    end
    else if (adv) begin
        if (col_last) begin
            col_cnt <= 11'd0;
            row_cnt <= row_cnt + 11'd1;
        end
        else col_cnt <= col_cnt + 11'd1;

        if (cen_enable) begin
            if (cen_col == img_w - 11'd1) begin
                cen_col <= 11'd0;
                cen_row <= cen_row + 11'd1;
            end
            else cen_col <= cen_col + 11'd1;
        end
    end
end

// SRAM read address
always @(*) begin
    if (state == IDLE) lb_raddr = 11'd0;
    else if (!adv)     lb_raddr = col_cnt;
    else if (col_last) lb_raddr = 11'd0;
    else               lb_raddr = col_cnt + 11'd1;
end

// SRAM write
always @(posedge clk) begin
    if (!s_rst_n) begin
        lb_wen   <= 1'b1;
        lb_waddr <= 11'd0;
        lb_wdata <= 48'd0;
    end
    else begin
        lb_wen <= !adv;
        if (adv) begin
            lb_waddr <= col_cnt;
            lb_wdata <= data_org[DW*4 - 1 : 0];
        end
    end
end

// window loading
always @(posedge clk) begin
    if (!s_rst_n) begin
        for (i = 0; i < 5; i = i + 1) window[i] <= {DW*5{1'b0}};
    end
    else if (adv) begin
        for (i = 0; i < 4; i = i + 1) window[i] <= window[i+1];
        window[4] <= data_org;
    end
end

// window position
always @(posedge clk) begin
    if (!s_rst_n) begin
        win_valid <= 1'b0;
        win_row   <= 11'd0;
        win_col   <= 11'd0;
    end
    else if (out_ready) begin
        win_valid <= cen_enable;
        if (cen_enable) begin
            win_row <= cen_row;
            win_col <= cen_col;
        end
    end
end

// window taps: pick(row k, col j), k = 0 top, j = 0 left
function [DW-1:0] pick;
    input [DW*5-1:0] col_word;
    input [2:0]      k;
    begin
        pick = col_word[(4-k)*DW +: DW];
    end
endfunction

// mirror padding
wire top0 = (win_row == 11'd0);
wire top1 = (win_row == 11'd1);
wire bot0 = (win_row == img_h - 11'd1);
wire bot1 = (win_row == img_h - 11'd2);
wire lft0 = (win_col == 11'd0);
wire lft1 = (win_col == 11'd1);
wire rgt0 = (win_col == img_w - 11'd1);
wire rgt1 = (win_col == img_w - 11'd2);

wire [2:0] rm2 = top0 ? 3'd4 : (top1 ? 3'd2 : 3'd0);
wire [2:0] rm1 = top0 ? 3'd3 : 3'd1;
wire [2:0] rp1 = bot0 ? 3'd1 : 3'd3;
wire [2:0] rp2 = bot0 ? 3'd0 : (bot1 ? 3'd2 : 3'd4);
wire [2:0] cm2 = lft0 ? 3'd4 : (lft1 ? 3'd2 : 3'd0);
wire [2:0] cm1 = lft0 ? 3'd3 : 3'd1;
wire [2:0] cp1 = rgt0 ? 3'd1 : 3'd3;
wire [2:0] cp2 = rgt0 ? 3'd0 : (rgt1 ? 3'd2 : 3'd4);

// MHC taps
wire [DW-1:0] tC  = pick(window[2],   3'd2);
wire [DW-1:0] tN  = pick(window[2],   rm1);
wire [DW-1:0] tS  = pick(window[2],   rp1);
wire [DW-1:0] tW  = pick(window[cm1], 3'd2);
wire [DW-1:0] tE  = pick(window[cp1], 3'd2);
wire [DW-1:0] tN2 = pick(window[2],   rm2);
wire [DW-1:0] tS2 = pick(window[2],   rp2);
wire [DW-1:0] tW2 = pick(window[cm2], 3'd2);
wire [DW-1:0] tE2 = pick(window[cp2], 3'd2);
wire [DW-1:0] tNW = pick(window[cm1], rm1);
wire [DW-1:0] tNE = pick(window[cp1], rm1);
wire [DW-1:0] tSW = pick(window[cm1], rp1);
wire [DW-1:0] tSE = pick(window[cp1], rp1);

// MHC kernels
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

// round and clip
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

// Bayer site select (RGGB)
wire [1:0]   site = {win_row[0], win_col[0]};
reg [DW-1:0] r_n, g_n, b_n;

always @(*) begin
    case (site)
        2'b00:   begin r_n = tC;     g_n = v_g; b_n = v_diag; end
        2'b01:   begin r_n = v_row;  g_n = tC;  b_n = v_col;  end
        2'b10:   begin r_n = v_col;  g_n = tC;  b_n = v_row;  end
        default: begin r_n = v_diag; g_n = v_g; b_n = tC;     end
    endcase
end

// start of frame
reg sof_pend;

always @(posedge clk) begin
    if (!s_rst_n)                            sof_pend <= 1'b0;
    else if (in_valid && in_ready && in_sof) sof_pend <= 1'b1;
    else if (out_valid && out_ready)         sof_pend <= 1'b0;
end

assign out_sof = sof_pend && out_valid;

// output register
always @(posedge clk) begin
    if (!s_rst_n) begin
        out_valid <= 1'b0;
        R_pixel   <= {DW{1'b0}};
        G_pixel   <= {DW{1'b0}};
        B_pixel   <= {DW{1'b0}};
    end
    else if (out_ready) begin
        out_valid <= win_valid;
        if (win_valid) begin
            R_pixel <= r_n;
            G_pixel <= g_n;
            B_pixel <= b_n;
        end
    end
end

endmodule
