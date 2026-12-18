//==================================================
// tb_DN.v - self-checking TB for the streaming DN
// Patterns from sim/gen_dn.py: in_dn.hex (raster), golden_dn.hex (raster)
// Input: first 3 rows column-major, then raster. Output: raster.
// +SIZE=0..4  +PAT=dir  +FRAMES=n  +FULL (no gaps, no backpressure)  +WAVE
//==================================================
module tb_DN;
reg clk, rst_n, in_valid, out_ready;
reg [11:0] pixel_in;
reg [2:0] img_size;
wire [47:0] sram_rdata_DN, sram_wdata_DN;
wire [10:0] sram_addr_DN;
wire sram_wen_DN, in_ready, out_valid;
wire [11:0] pixel_out;

DN dut (
    .clk(clk), .rst_n(rst_n), .in_valid(in_valid),
    .out_ready(out_ready), .pixel_in(pixel_in), .img_size(img_size),
    .sram_rdata_DN(sram_rdata_DN), .pixel_out(pixel_out),
    .in_ready(in_ready), .out_valid(out_valid),
    .sram_wdata_DN(sram_wdata_DN), .sram_wen_DN(sram_wen_DN),
    .sram_addr_DN(sram_addr_DN),
    .in_sof(1'b0), .out_sof()
);

//----------------------------------
// line buffer SRAM: async read, shared address
//----------------------------------
reg [47:0] sram_mem [0:1919];
assign sram_rdata_DN = sram_mem[sram_addr_DN];
always @(posedge clk) begin
    if (!sram_wen_DN) sram_mem[sram_addr_DN] <= sram_wdata_DN;
end

initial clk = 1'b0;
always #2.5 clk = ~clk;

reg [11:0] img  [0:2073599];
reg [11:0] gold [0:2073599];
reg [8*256-1:0] pat;
integer W, H, N, size, frames, f, tx, rx, cyc, errors, full, total_cyc;
reg [31:0] rng;
reg pend;

function integer in_addr;
    input integer idx;
    begin
        if (idx < 3*W) in_addr = (idx % 3) * W + idx / 3;
        else           in_addr = idx;
    end
endfunction

initial begin
    if (!$value$plusargs("SIZE=%d", size)) size = 0;
    if (!$value$plusargs("FRAMES=%d", frames)) frames = 2;
    if (!$value$plusargs("PAT=%s", pat)) pat = "pat";
    full = $test$plusargs("FULL");
    case (size)
        0: begin W = 256;  H = 256;  end
        1: begin W = 512;  H = 512;  end
        2: begin W = 640;  H = 480;  end
        3: begin W = 1280; H = 720;  end
        default: begin W = 1920; H = 1080; end
    endcase
    N = W * H;
    $readmemh({pat, "/in_dn.hex"}, img);
    $readmemh({pat, "/golden_dn.hex"}, gold);
    if ($test$plusargs("WAVE")) begin
        $dumpfile("DN.vcd");
        $dumpvars(0, tb_DN);
    end
    img_size = size;
    rst_n = 1'b0; in_valid = 1'b0; out_ready = 1'b0; pixel_in = 12'd0;
    pend = 1'b0; errors = 0; total_cyc = 0; rng = 32'h1234567;
    repeat (3) @(negedge clk);
    rst_n = 1'b1;
    for (f = 0; f < frames; f = f + 1) begin
        tx = 0; rx = 0; cyc = 0;
        while (rx < N) begin
            @(negedge clk);
            rng = {rng[30:0], rng[31]^rng[21]^rng[1]^rng[0]};
            if (!pend) in_valid = (tx < N) && (full || rng[3:1] != 3'b000);
            pixel_in = (tx < N) ? img[in_addr(tx)] : 12'd0;
            out_ready = full || (rng[7:5] != 3'b000);
            @(posedge clk);
            cyc = cyc + 1;
            if (out_valid && out_ready) begin
                if (pixel_out !== gold[rx]) begin
                    errors = errors + 1;
                    if (errors <= 10)
                        $display("MISMATCH frame=%0d idx=%0d (r%0d,c%0d) exp=%0d got=%0d",
                                 f, rx, rx / W, rx % W, gold[rx], pixel_out);
                end
                rx = rx + 1;
            end
            pend = in_valid && !in_ready;
            if (in_valid && in_ready) tx = tx + 1;
            if (cyc > 4*N + 10000) begin
                $display("FAIL: timeout frame=%0d tx=%0d rx=%0d", f, tx, rx);
                $finish;
            end
        end
        @(negedge clk); in_valid = 1'b0;
        total_cyc = total_cyc + cyc;
        $display("frame %0d %0dx%0d: %0d px, %0d cycles (%.3f cycles/px)", f, W, H, N, cyc, cyc * 1.0 / N);
    end
    repeat (20) begin
        @(posedge clk);
        if (out_valid) begin
            $display("FAIL: extra output after frame");
            $finish;
        end
    end
    if (errors == 0) $display("ALL TESTS PASS: frames=%0d", frames);
    else             $display("FAIL: %0d mismatches", errors);
    $finish;
end
endmodule
