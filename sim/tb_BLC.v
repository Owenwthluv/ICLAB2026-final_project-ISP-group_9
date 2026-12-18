// Verilog-2001 self-checking testbench.
// FAIL messages terminate simulation via $finish; inspect log for ALL TESTS PASS.

module tb_BLC;
    localparam BLC_WIDTH = 12;
    localparam [1:0] S_IDLE = 2'b00, S_CORE = 2'b01,
                     S_STALL = 2'b10;

    reg clk;
    initial clk = 1'b0;
    always #2.5 clk = ~clk;  // 200 MHz

    reg rst_n, in_valid, out_ready;
    reg [BLC_WIDTH-1:0] pixel_in;
    reg [BLC_WIDTH-1:0] black_level_r, black_level_gr;
    reg [BLC_WIDTH-1:0] black_level_gb, black_level_b;
    reg [2:0] img_size;
    wire in_ready, out_valid;
    wire [BLC_WIDTH-1:0] pixel_out;

    BLC #(.BLC_WIDTH(BLC_WIDTH)) dut (
        .clk(clk), .rst_n(rst_n),
        .in_valid(in_valid), .out_ready(out_ready),
        .pixel_in(pixel_in), .img_size(img_size),
        .in_ready(in_ready), .out_valid(out_valid), .pixel_out(pixel_out),
        .in_sof(1'b0), .out_sof(),
        .black_level_r(black_level_r), .black_level_gr(black_level_gr),
        .black_level_gb(black_level_gb), .black_level_b(black_level_b)
    );

    integer W, H, N;
    integer tx_count, rx_count, cycle_count, test_id, frames_passed;
    integer total_checked;
    reg accepted_in, accepted_out;
    reg prev_stall;
    reg [BLC_WIDTH-1:0] held_pixel;

    //==================================================
    // Independent coordinate reference (no DUT counter in golden model)
    // First 3 rows: column-major; remaining rows: row-major.
    //==================================================
    function integer ref_row;
        input integer idx;
        if (idx < 3*W) ref_row = idx % 3;
        else           ref_row = idx / W;
    endfunction

    function integer ref_col;
        input integer idx;
        if (idx < 3*W) ref_col = idx / 3;
        else           ref_col = idx % W;
    endfunction

    function integer ref_black;
        input integer idx;
        integer r, c;
        begin
            r = ref_row(idx);
            c = ref_col(idx);
            case (2*(r%2) + c%2)
                0: ref_black = black_level_r;
                1: ref_black = black_level_gr;
                2: ref_black = black_level_gb;
                3: ref_black = black_level_b;
                default: ref_black = 0;
            endcase
        end
    endfunction

    // Stimulus covers underflow, equality, normal subtraction, full scale.
    function [BLC_WIDTH-1:0] raw_pixel;
        input integer idx;
        integer b, v;
        begin
            b = ref_black(idx);
            case (idx % 8)
                0: v = 0;
                1: v = b-1;
                2: v = b;
                3: v = b+1;
                4: v = 4095;
                default: v = (idx*37 + test_id*53 + 97) % 4096;
            endcase
            // Nonzero first pixel makes the no-input stall test observable.
            if (idx == 0) v = b + 321;
            // Distinct, nonzero golden results for the two tail pixels.
            if (idx == N-2) v = b + 701;
            if (idx == N-1) v = b + 1303;
            raw_pixel = v;
        end
    endfunction

    function [BLC_WIDTH-1:0] golden;
        input integer idx;
        integer p, b;
        begin
            p = raw_pixel(idx);
            b = ref_black(idx);
            golden = (p > b) ? p-b : 0;
        end
    endfunction

    //==================================================
    // One cycle: drive at negedge, sample handshake at posedge.
    // Internal state checks by caller occur AFTER NBA updates (#1).
    //==================================================
    task step;
        input offer;
        input ready;
        reg [BLC_WIDTH-1:0] exp_pixel;
        begin
            @(negedge clk);
            in_valid = offer;
            out_ready = ready;
            pixel_in = (tx_count < N) ? raw_pixel(tx_count) : 0;

            @(posedge clk);
            cycle_count = cycle_count + 1;
            if (cycle_count > 10*N + 100)
                begin
                    $display("FAIL: Timeout: test=%0d tx=%0d rx=%0d state=%b",
                       test_id, tx_count, rx_count, dut.state);
                    $finish;
                end

            if ((in_ready !== 1'b0 && in_ready !== 1'b1) ||
                (out_valid !== 1'b0 && out_valid !== 1'b1))
                begin
                    $display("FAIL: Unknown handshake signal: test=%0d", test_id);
                    $finish;
                end

            // Ready/valid rule: once stalled, data and valid must hold
            // even on the cycle when the receiver becomes ready again.
            if (prev_stall && ((out_valid !== 1'b1) ||
                               (pixel_out !== held_pixel)))
                begin
                    $display("FAIL: Output changed while stalled: test=%0d rx=%0d",
                       test_id, rx_count);
                    $finish;
                end
            prev_stall = out_valid && !out_ready;
            if (prev_stall) held_pixel = pixel_out;

            accepted_in  = in_valid && in_ready;
            accepted_out = out_valid && out_ready;

            // Check output before updating tx_count: this DUT has a register,
            // so a same-edge input cannot be the output on that very edge.
            if (accepted_out) begin
                if (rx_count >= tx_count || rx_count >= N)
                    begin
                        $display("FAIL: Unexpected/duplicate output: test=%0d tx=%0d rx=%0d",
                           test_id, tx_count, rx_count);
                        $finish;
                    end
                exp_pixel = golden(rx_count);
                if (pixel_out !== exp_pixel)
                    begin
                        $display("FAIL: Mismatch test=%0d idx=%0d row=%0d col=%0d exp=%h got=%h",
                           test_id, rx_count, ref_row(rx_count), ref_col(rx_count),
                           exp_pixel, pixel_out);
                        $finish;
                    end
                rx_count = rx_count + 1;
                total_checked = total_checked + 1;
            end

            if (accepted_in) begin
                if (tx_count >= N)
                    begin
                        $display("FAIL: Accepted extra input: test=%0d", test_id);
                        $finish;
                    end
                if (dut.row_cnt !== ref_row(tx_count) ||
                    dut.column_cnt !== ref_col(tx_count))
                    begin
                        $display("FAIL: Coordinate error idx=%0d expected=(%0d,%0d) actual=(%0d,%0d)",
                           tx_count, ref_row(tx_count), ref_col(tx_count),
                           dut.row_cnt, dut.column_cnt);
                        $finish;
                    end
                if ((dut.finish !== (tx_count == N-1)) ||
                    (dut.sof !== (tx_count < 3*W)))
                    begin
                        $display("FAIL: finish/sof mismatch: idx=%0d N=%0d", tx_count, N);
                        $finish;
                    end
                tx_count = tx_count + 1;
            end
            #1;
        end
    endtask

    //==================================================
    // Configure each frame; deliberately do NOT reset between frames.
    //==================================================
    task start_frame;
        input integer id;
        input [2:0] size_code;
        begin
            @(negedge clk);
            test_id = id;
            img_size = size_code;
            case (size_code)
                3'd0: begin W=256;  H=256;  end
                3'd1: begin W=512;  H=512;  end
                3'd2: begin W=640;  H=480;  end
                3'd3: begin W=1280; H=720;  end
                3'd4: begin W=1920; H=1080; end
                default: begin
                    $display("FAIL: Unsupported img_size");
                    $finish;
                end
            endcase
            N = W*H;
            tx_count = 0;
            rx_count = 0;
            cycle_count = 0;
            prev_stall = 1'b0;
            held_pixel = 0;
            black_level_r  = 12'd256;
            black_level_gr = {$random} % 4096;
            black_level_gb = {$random} % 1024;
            black_level_b  = (frames_passed == 0) ? 12'd0 : 12'd4095;
            in_valid = 1'b0;
            out_ready = 1'b0;
            pixel_in = 0;
            @(posedge clk); #1;
            if (dut.state !== S_IDLE || dut.row_cnt !== 11'd0 ||
                dut.column_cnt !== 11'd0 || out_valid !== 1'b0)
                begin
                    $display("FAIL: Frame did not start cleanly: test=%0d", id);
                    $finish;
                end
            if (dut.row_width !== H-1 || dut.column_width !== W-1)
                begin
                    $display("FAIL: Size decode error: code=%0d", size_code);
                    $finish;
                end
            $display("START test=%0d size=%0dx%0d pixels=%0d time=%0t", id,W,H,N,$time);
        end
    endtask

    task finish_frame;
        begin
            if (tx_count != N || rx_count != N)
                begin
                    $display("FAIL: Frame count mismatch: tx=%0d rx=%0d expected=%0d", tx_count, rx_count,N);
                    $finish;
                end
            if (dut.state !== S_IDLE || dut.result_valid !== 1'b0 ||
                dut.row_cnt !== 11'd0 || dut.column_cnt !== 11'd0)
                begin
                    $display("FAIL: Frame cleanup error: test=%0d", test_id);
                    $finish;
                end
            // Keep receiver ready to expose a stale or duplicate valid.
            repeat (4) step(1'b0, 1'b1);
            if (out_valid !== 1'b0 || in_ready !== 1'b0 || dut.sof !== 1'b1)
                begin
                    $display("FAIL: Idle handshake mismatch: test=%0d", test_id);
                    $finish;
                end
            frames_passed = frames_passed + 1;
            $display("PASS test=%0d tx=%0d rx=%0d cycles=%0d", test_id,tx_count,rx_count,cycle_count);
        end
    endtask

    //==================================================
    // TEST 1: last input offered while the previous output is stalled.
    // The last pixel must wait, then CORE -> IDLE on its acceptance.
    //==================================================
    task test_tail_collision;
        begin
            start_frame(1, 3'd0);
            while (tx_count < N-1) step(1'b1, 1'b1);
            if (rx_count != N-2 || dut.state !== S_CORE ||
                pixel_out !== golden(N-2) || out_valid !== 1'b1)
                begin
                    $display("FAIL: TEST 1: tail setup error");
                    $finish;
                end
            $display("TEST 1 tail collision at time=%0t", $time);
            step(1'b1, 1'b0);
            if (accepted_in || accepted_out || dut.state !== S_STALL ||
                pixel_out !== golden(N-2) || in_ready !== 1'b0)
                begin
                    $display("FAIL: TEST 1: input accepted over a stalled output");
                    $finish;
                end
            repeat (3) begin
                step(1'b1, 1'b0);
                if (accepted_in || dut.state !== S_STALL || pixel_out !== golden(N-2))
                    begin
                        $display("FAIL: TEST 1: penultimate data not held");
                        $finish;
                    end
            end
            step(1'b1, 1'b1);
            if (accepted_in || rx_count != N-1 || dut.state !== S_CORE)
                begin
                    $display("FAIL: TEST 1: STALL -> CORE error");
                    $finish;
                end
            step(1'b1, 1'b1);
            if (!accepted_in || tx_count != N || dut.state !== S_IDLE ||
                out_valid !== 1'b1 || pixel_out !== golden(N-1))
                begin
                    $display("FAIL: TEST 1: CORE -> IDLE on finish error");
                    $finish;
                end
            step(1'b0, 1'b1);
            finish_frame;
        end
    endtask

    //==================================================
    // TEST 2: final pixel is held in IDLE when out_ready is low.
    //==================================================
    task test_final_stall;
        begin
            start_frame(2, 3'd0);
            while (tx_count < N) step(1'b1, 1'b1);
            if (dut.state !== S_IDLE || rx_count != N-1 ||
                pixel_out !== golden(N-1))
                begin
                    $display("FAIL: TEST 2: final stall setup error");
                    $finish;
                end
            $display("TEST 2 final stall at time=%0t", $time);
            repeat (5) begin
                step(1'b0, 1'b0);
                if (dut.state !== S_IDLE || out_valid !== 1'b1 ||
                    in_ready !== 1'b0 || pixel_out !== golden(N-1) || rx_count != N-1)
                    begin
                        $display("FAIL: TEST 2: final pixel lost or changed");
                        $finish;
                    end
            end
            step(1'b0, 1'b1);
            finish_frame;
        end
    endtask

    //==================================================
    // TEST 3: stall with NO new input, plus empty CORE bubbles.
    //==================================================
    task test_stall_no_input;
        begin
            start_frame(3, 3'd0);
            step(1'b1, 1'b1);
            if (accepted_in || dut.state !== S_CORE)
                begin
                    $display("FAIL: TEST 3: IDLE -> CORE error");
                    $finish;
                end
            step(1'b1, 1'b1);
            if (!accepted_in || tx_count != 1)
                begin
                    $display("FAIL: TEST 3: first pixel not accepted in CORE");
                    $finish;
                end
            step(1'b0, 1'b0);
            if (dut.state !== S_STALL || out_valid !== 1'b1 || pixel_out !== golden(0))
                begin
                    $display("FAIL: TEST 3: output not held in STALL");
                    $finish;
                end
            repeat (3) step(1'b0, 1'b0);
            step(1'b0, 1'b1);
            if (dut.state !== S_STALL || out_valid !== 1'b0 || rx_count != 1)
                begin
                    $display("FAIL: TEST 3: stale valid after stall");
                    $finish;
                end
            repeat (4) step(1'b0, 1'b1);
            step(1'b1, 1'b1);
            if (accepted_in || dut.state !== S_CORE)
                begin
                    $display("FAIL: TEST 3: STALL -> CORE error");
                    $finish;
                end
            step(1'b1, 1'b1);
            step(1'b0, 1'b1);
            if (dut.result_valid !== 1'b0 || out_valid !== 1'b0 || rx_count != 2)
                begin
                    $display("FAIL: TEST 3: valid not cleared after send");
                    $finish;
                end
            repeat (4) step(1'b0, 1'b1);
            while (tx_count < N) step(1'b1, 1'b1);
            step(1'b0, 1'b1);
            finish_frame;
        end
    endtask

    //==================================================
    // TEST 4: pseudorandom source gaps and receiver backpressure.
    // The source obeys ready/valid: holds a pending offer until accepted.
    //==================================================
    task test_random;
        reg [31:0] rng;
        reg pending_offer, offer, ready;
        begin
            start_frame(4, 3'd0);
            rng = 32'h1aceb00c;
            pending_offer = 1'b0;
            while (rx_count < N) begin
                rng = {rng[30:0], rng[31]^rng[21]^rng[1]^rng[0]};
                offer = (tx_count < N) && (pending_offer || rng[4] || rng[8]);
                ready = rng[12] || rng[16];
                step(offer, ready);
                pending_offer = offer && !accepted_in;
            end
            finish_frame;
        end
    endtask

    // Optional full-frame test for remaining image sizes.
    task test_full_size;
        input [2:0] size_code;
        begin
            start_frame(10+size_code, size_code);
            while (tx_count < N) step(1'b1, 1'b1);
            step(1'b0, 1'b1);
            finish_frame;
        end
    endtask

    //==================================================
    // Main test sequence
    //==================================================
    initial begin
        rst_n = 1'b0;
        in_valid = 1'b0;
        out_ready = 1'b0;
        pixel_in = 0;
        img_size = 0;
        black_level_r = 0; black_level_gr = 0;
        black_level_gb = 0; black_level_b = 0;
        frames_passed = 0;
        total_checked = 0;
        if ($test$plusargs("WAVE")) begin
            $dumpfile("BLC.vcd");
            $dumpvars(0, tb_BLC);
        end
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        test_tail_collision;
        test_final_stall;
        test_stall_no_input;
        test_random;
        if ($test$plusargs("ALL_SIZES")) begin
            test_full_size(3'd1);
            test_full_size(3'd2);
            test_full_size(3'd3);
            test_full_size(3'd4);
        end
        $display("============================================");
        $display("ALL TESTS PASS: frames=%0d checked_pixels=%0d", frames_passed,total_checked);
        $display("============================================");
        $finish;
    end
endmodule
