//==============================================================================
// tb_ISP.v  --  full ISP testbench for hdl/ISP_TOP_draft.v (module ISP)
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
//
// A pattern is a set of images of one size and one configuration.
// Start of pattern: s_rst_n, then write cfg (BL + CCM) once from <dir>/cfg.hex.
// Each image is then fed twice without reset (feed 0: AWB gain 1.0 and
// measure, feed 1: apply the measured gain).
//
// Image directories from sim/gen_isp.py:
//   cfg.hex, in_bayer.hex, golden_isp_f<k>.hex, golden_blc/dn/dm.hex, golden_awb_f<k>.hex
//
// Plusargs:
//   +PAT=<dir>     pattern directory (default pat0)
//   +IMGS=<n>      pattern holds n images in <dir>/img00 .. img<n-1>
//                  (default: <dir> itself is the only image)
//   +SIZE=<0..4>   img_size code, must match the pattern
//   +PROBE         also check BLC / DN / demosaic / AWB streams inside the top,
//                  and sof (high on the first beat only) at every stage output
//   +DUMP          write out_isp_f<k>.hex (DUT output) into the pattern directory
//   +WAVE          dump waveform (isp.vcd)
//
// Table of contents
//   1. Parameters and signals
//   2. DUT
//   3. Input SRAM model        (1-cycle read)
//   4. DN line buffer model    (async read, shared address)
//   5. DM line buffer model    (1-cycle read, separate raddr/waddr)
//   6. Output SRAM model       (write capture, address check)
//   7. Clock and reset
//   8. Stream probes           (+PROBE)
//   9. Tasks: write_cfg, load_image, run_frame, check_frame
//  10. Main sequence and summary
//==============================================================================
`define MAX_PX 2073600

module tb_ISP;

//------------------------------------------------------------------------------
// 1. Parameters and signals
//------------------------------------------------------------------------------
parameter CYCLE   = 5.0;
parameter TIMEOUT = 4;

reg         clk, s_rst_n, enable;
reg  [2:0]  img_size;
wire        busy, done;

wire [20:0] sram_raddr_in;
reg  [11:0] sram_data_in;

wire [10:0] sram_addr_DN;
wire [47:0] sram_wdata_DN, sram_rdata_DN;
wire        sram_wen_DN;

wire [10:0] sram_raddr_DM, sram_waddr_DM;
wire [47:0] sram_wdata_DM;
reg  [47:0] sram_rdata_DM;
wire        sram_wen_DM;

wire [23:0] sram_wdata_out;
wire [20:0] sram_waddr_out;
wire        sram_wen_out;

reg  [11:0] img      [0:`MAX_PX-1];
reg  [23:0] out_mem  [0:`MAX_PX-1];
reg  [23:0] gold     [0:`MAX_PX-1];
reg  [11:0] gold_blc [0:`MAX_PX-1];
reg  [11:0] gold_dn  [0:`MAX_PX-1];
reg  [35:0] gold_dm  [0:`MAX_PX-1];
reg  [35:0] gold_awb [0:`MAX_PX-1];

reg  [8*256-1:0] pat, img_dir;
reg  [41:0]      cfg_mem [0:15];
integer          imgs, img_k, n_img;

reg         cfg_valid;
reg  [9:0]  cfg_addr;
reg  [31:0] cfg_wdata;
wire        cfg_ready;
integer W, H, N, frames, f, i;
integer wr_cnt, wr_err, cyc, err, total_err;
integer n_blc, n_dn, n_dm, n_awb, e_blc, e_dn, e_dm, e_awb;
integer n_ccm, n_gm, e_sof;
reg     probe;

//------------------------------------------------------------------------------
// 2. DUT
//------------------------------------------------------------------------------
ISP u_isp (
    .clk           (clk),
    .s_rst_n       (s_rst_n),
    .enable        (enable),
    .busy          (busy),
    .done          (done),
    .img_size      (img_size),
    .cfg_valid     (cfg_valid),
    .cfg_ready     (cfg_ready),
    .cfg_addr      (cfg_addr),
    .cfg_wdata     (cfg_wdata),
    .sram_data_in  (sram_data_in),
    .sram_raddr_in (sram_raddr_in),
    .sram_rdata_DN (sram_rdata_DN),
    .sram_addr_DN  (sram_addr_DN),
    .sram_wdata_DN (sram_wdata_DN),
    .sram_wen_DN   (sram_wen_DN),
    .sram_rdata_DM (sram_rdata_DM),
    .sram_raddr_DM (sram_raddr_DM),
    .sram_waddr_DM (sram_waddr_DM),
    .sram_wdata_DM (sram_wdata_DM),
    .sram_wen_DM   (sram_wen_DM),
    .sram_wdata_out(sram_wdata_out),
    .sram_waddr_out(sram_waddr_out),
    .sram_wen_out  (sram_wen_out)
);

//------------------------------------------------------------------------------
// 3. Input SRAM model
//------------------------------------------------------------------------------
always @(posedge clk) sram_data_in <= img[sram_raddr_in];

//------------------------------------------------------------------------------
// 4. DN line buffer model
//------------------------------------------------------------------------------
reg [47:0] lb_dn [0:1919];
assign sram_rdata_DN = lb_dn[sram_addr_DN];
always @(posedge clk) if (!sram_wen_DN) lb_dn[sram_addr_DN] <= sram_wdata_DN;

//------------------------------------------------------------------------------
// 5. DM line buffer model
//------------------------------------------------------------------------------
reg [47:0] lb_dm [0:1919];
always @(posedge clk) begin
    sram_rdata_DM <= lb_dm[sram_raddr_DM];
    if (!sram_wen_DM) lb_dm[sram_waddr_DM] <= sram_wdata_DM;
end

//------------------------------------------------------------------------------
// 6. Output SRAM model
//------------------------------------------------------------------------------
always @(posedge clk) begin
    if (s_rst_n && !sram_wen_out) begin
        if (sram_waddr_out >= N) begin
            wr_err = wr_err + 1;
            if (wr_err <= 5) $display("  ERROR: output address %0d out of range", sram_waddr_out);
        end
        else out_mem[sram_waddr_out] <= sram_wdata_out;
        wr_cnt = wr_cnt + 1;
    end
end

//------------------------------------------------------------------------------
// 7. Clock and reset
//------------------------------------------------------------------------------
initial clk = 1'b0;
always #(CYCLE/2.0) clk = ~clk;

always @(posedge clk) if (busy) cyc = cyc + 1;

//------------------------------------------------------------------------------
// 8. Stream probes
//------------------------------------------------------------------------------
function integer blc_order;
    input integer k;
    begin
        if (k < 3*W) blc_order = (k % 3) * W + k / 3;
        else         blc_order = k;
    end
endfunction

always @(posedge clk) begin
    if (probe && s_rst_n) begin
        if (u_isp.blc_valid && u_isp.dn_in_ready) begin
            if (u_isp.blc_sof !== (n_blc == 0)) e_sof = e_sof + 1;
            if (u_isp.blc_data !== gold_blc[blc_order(n_blc)]) e_blc = e_blc + 1;
            n_blc = n_blc + 1;
        end
        if (u_isp.dn_valid && u_isp.dm_in_ready) begin
            if (u_isp.dn_sof !== (n_dn == 0)) e_sof = e_sof + 1;
            if (u_isp.dn_data !== gold_dn[n_dn]) e_dn = e_dn + 1;
            n_dn = n_dn + 1;
        end
        if (u_isp.dm_valid && u_isp.awb_in_ready) begin
            if (u_isp.dm_sof !== (n_dm == 0)) e_sof = e_sof + 1;
            if ({u_isp.dm_r, u_isp.dm_g, u_isp.dm_b} !== gold_dm[n_dm]) e_dm = e_dm + 1;
            n_dm = n_dm + 1;
        end
        if (u_isp.awb_valid && u_isp.ccm_in_ready) begin
            if (u_isp.awb_sof !== (n_awb == 0)) e_sof = e_sof + 1;
            if ({u_isp.awb_r, u_isp.awb_g, u_isp.awb_b} !== gold_awb[n_awb]) e_awb = e_awb + 1;
            n_awb = n_awb + 1;
        end
        if (u_isp.ccm_valid && u_isp.gm_in_ready) begin
            if (u_isp.ccm_sof !== (n_ccm == 0)) e_sof = e_sof + 1;
            n_ccm = n_ccm + 1;
        end
        if (u_isp.gm_valid) begin
            if (u_isp.gm_sof !== (n_gm == 0)) e_sof = e_sof + 1;
            n_gm = n_gm + 1;
        end
    end
end

//------------------------------------------------------------------------------
// 9. Tasks
//------------------------------------------------------------------------------
task run_frame;
    begin
        wr_cnt = 0; wr_err = 0; cyc = 0;
        n_blc = 0; n_dn = 0; n_dm = 0; n_awb = 0;
        e_blc = 0; e_dn = 0; e_dm = 0; e_awb = 0;
        n_ccm = 0; n_gm = 0; e_sof = 0;
        @(negedge clk);
        enable   = 1'b1;
        img_size = (W == 256) ? 3'd0 : (W == 512) ? 3'd1 : (W == 640) ? 3'd2 :
                   (W == 1280) ? 3'd3 : 3'd4;
        @(negedge clk);
        enable   = 1'b0;
        img_size = 3'd7;
        fork : wait_done
            begin
                @(posedge done);
                disable wait_done;
            end
            begin
                repeat (TIMEOUT * N + 10000) @(posedge clk);
                $display("  FAIL: timeout, frame %0d, %0d of %0d pixels written", f, wr_cnt, N);
                $finish;
            end
        join
        @(negedge clk);
    end
endtask

task check_frame;
    integer e_r, e_g, e_b;
    begin
        err = 0; e_r = 0; e_g = 0; e_b = 0;
        for (i = 0; i < N; i = i + 1) begin
            if (out_mem[i] !== gold[i]) begin
                err = err + 1;
                if (out_mem[i][23:16] !== gold[i][23:16]) e_r = e_r + 1;
                if (out_mem[i][15:8]  !== gold[i][15:8])  e_g = e_g + 1;
                if (out_mem[i][7:0]   !== gold[i][7:0])   e_b = e_b + 1;
                if (err <= 10)
                    $display("  mismatch (r%0d,c%0d): exp %h got %h", i / W, i % W, gold[i], out_mem[i]);
            end
        end
        if (wr_cnt != N) err = err + 1;
        if (probe) err = err + e_sof;
        total_err = total_err + err;
        $display("  frame %0d: %0d writes, %0d cycles, %.3f cycles/px, %.3f ms @200MHz, %0d errors (R %0d G %0d B %0d)",
                 f, wr_cnt, cyc, cyc * 1.0 / N, cyc * 0.000005, err, e_r, e_g, e_b);
        if (probe)
            $display("  probes: BLC %0d/%0d err  DN %0d/%0d err  DM %0d/%0d err  AWB %0d/%0d err  SOF %0d err",
                     e_blc, n_blc, e_dn, n_dn, e_dm, n_dm, e_awb, n_awb, e_sof);
    end
endtask

task write_cfg;
    integer k;
    begin
        for (k = 0; k < 16; k = k + 1) cfg_mem[k] = {42{1'bx}};
        $readmemh({pat, "/cfg.hex"}, cfg_mem);
        for (k = 0; k < 16; k = k + 1) begin
            if (cfg_mem[k][0] !== 1'bx) begin
                @(negedge clk);
                cfg_valid = 1'b1;
                cfg_addr  = cfg_mem[k][41:32];
                cfg_wdata = cfg_mem[k][31:0];
                @(posedge clk);
                while (!cfg_ready) @(posedge clk);
            end
        end
        @(negedge clk);
        cfg_valid = 1'b0;
    end
endtask

task load_image;
    input integer k;
    reg [7:0] d1, d0;
    begin
        if (imgs == 0) img_dir = pat;
        else begin
            d1 = 8'd48 + k / 10;
            d0 = 8'd48 + k % 10;
            img_dir = {pat, "/img", d1, d0};
        end
        $readmemh({img_dir, "/in_bayer.hex"}, img, 0, N-1);
        if (probe) begin
            $readmemh({img_dir, "/golden_blc.hex"}, gold_blc, 0, N-1);
            $readmemh({img_dir, "/golden_dn.hex"},  gold_dn,  0, N-1);
            $readmemh({img_dir, "/golden_dm.hex"},  gold_dm,  0, N-1);
        end
    end
endtask

//------------------------------------------------------------------------------
// 10. Main sequence and summary
//------------------------------------------------------------------------------
initial begin
    if (!$value$plusargs("PAT=%s", pat)) pat = "pat0";
    if (!$value$plusargs("SIZE=%d", i)) i = 0;
    if (!$value$plusargs("IMGS=%d", imgs)) imgs = 0;
    probe = $test$plusargs("PROBE");
    case (i)
        0: begin W = 256;  H = 256;  end
        1: begin W = 512;  H = 512;  end
        2: begin W = 640;  H = 480;  end
        3: begin W = 1280; H = 720;  end
        default: begin W = 1920; H = 1080; end
    endcase
    N = W * H;
    n_img = (imgs == 0) ? 1 : imgs;
    frames = 2;
    if ($test$plusargs("WAVE")) begin
        $dumpfile("isp.vcd");
        $dumpvars(0, tb_ISP);
    end
    $display("tb_ISP: %0s  %0dx%0d  %0d image(s) x %0d feeds", pat, W, H, n_img, frames);

    s_rst_n = 1'b0; enable = 1'b0; img_size = 3'd0; total_err = 0;
    cfg_valid = 1'b0; cfg_addr = 10'd0; cfg_wdata = 32'd0;
    repeat (4) @(negedge clk);
    s_rst_n = 1'b1;
    repeat (2) @(negedge clk);
    write_cfg;

    for (img_k = 0; img_k < n_img; img_k = img_k + 1) begin
        load_image(img_k);
        if (imgs != 0) $display(" image %0d: %0s", img_k, img_dir);
        for (f = 0; f < frames; f = f + 1) begin
            if (f == 0) begin
                $readmemh({img_dir, "/golden_isp_f0.hex"}, gold, 0, N-1);
                if (probe) $readmemh({img_dir, "/golden_awb_f0.hex"}, gold_awb, 0, N-1);
            end
            else begin
                $readmemh({img_dir, "/golden_isp_f1.hex"}, gold, 0, N-1);
                if (probe) $readmemh({img_dir, "/golden_awb_f1.hex"}, gold_awb, 0, N-1);
            end
            run_frame;
            check_frame;
            if ($test$plusargs("DUMP")) begin
                if (f == 0) $writememh({img_dir, "/out_isp_f0.hex"}, out_mem, 0, N-1);
                else        $writememh({img_dir, "/out_isp_f1.hex"}, out_mem, 0, N-1);
            end
            repeat (10) @(negedge clk);
        end
    end

    $display("==============================================================");
    if (total_err == 0) $display("ALL PASS  %0s  %0dx%0d  %0d image(s)", pat, W, H, n_img);
    else                $display("FAIL  %0s  %0d errors", pat, total_err);
    $display("==============================================================");
    $finish;
end

endmodule
