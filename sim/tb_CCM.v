`timescale 1ns/1ps
module tb_CCM;
    reg clk = 0;
    always #2.5 clk = ~clk;
    reg rst_n, in_valid, in_sof, out_ready;
    wire in_ready, out_valid, out_sof;
    reg [11:0] r_in, g_in, b_in;
    wire [11:0] r_out, g_out, b_out;
    reg signed [15:0] c00,c01,c02,c10,c11,c12,c20,c21,c22;
    CCM dut (.clk(clk),.rst_n(rst_n),.in_valid(in_valid),.in_ready(in_ready),
        .in_sof(in_sof),.r_in(r_in),.g_in(g_in),.b_in(b_in),
        .out_valid(out_valid),.out_ready(out_ready),.out_sof(out_sof),
        .r_out(r_out),.g_out(g_out),.b_out(b_out),
        .c00(c00),.c01(c01),.c02(c02),.c10(c10),.c11(c11),.c12(c12),
        .c20(c20),.c21(c21),.c22(c22));

    // Independent integer golden model; 64-bit signed arithmetic.
    function [11:0] golden;
        input [11:0] r,g,b;
        input signed [15:0] a,d,e;
        reg signed [63:0] rr,gg,bb,aa,dd,ee,v;
        begin
            rr=r; gg=g; bb=b; aa=a; dd=d; ee=e;
            v=rr*aa+gg*dd+bb*ee+64'sd2048;
            // Negative values clip to zero; division is exact floor for nonnegative values.
            if(v<0) golden=0;
            else if(v/4096>4095) golden=4095;
            else golden=v/4096;
        end
    endfunction

    reg [36:0] expected [0:32767];
    integer wr=0, rd=0, errors=0, stalls=0, cycles=0;
    reg held=0;
    reg [36:0] held_data;
    reg [2:0] model_valid=0;
    always @(posedge clk) begin
        if(!rst_n) begin
            wr=0; rd=0; held=0; model_valid=0;
            #0.001;
            if(out_valid !== 0 || out_sof !== 0 || {r_out,g_out,b_out} !== 36'd0) begin
                errors=errors+1; $display("ERROR reset outputs");
            end
        end else begin
            cycles=cycles+1;
            if(out_valid !== model_valid[2] || in_ready !== (!model_valid[2] || out_ready)) begin
                errors=errors+1; $display("ERROR handshake/latency cycle %0d",cycles);
            end
            if(held && (out_valid !== 1'b1 || {out_sof,r_out,g_out,b_out} !== held_data)) begin
                errors=errors+1; $display("ERROR output changed during stall");
            end
            if(out_valid && out_ready) begin
                if(rd>=wr) begin
                    errors=errors+1; $display("ERROR unexpected output");
                end else begin
                    if({out_sof,r_out,g_out,b_out} !== expected[rd]) begin
                        errors=errors+1;
                        $display("ERROR pixel %0d expected %h got %h",rd,expected[rd],{out_sof,r_out,g_out,b_out});
                    end
                    rd=rd+1;
                end
            end
            if(in_valid && in_ready) begin
                expected[wr]={in_sof,golden(r_in,g_in,b_in,c00,c01,c02),
                    golden(r_in,g_in,b_in,c10,c11,c12),golden(r_in,g_in,b_in,c20,c21,c22)};
                wr=wr+1;
            end
            held=out_valid && !out_ready;
            if(held) begin stalls=stalls+1; held_data={out_sof,r_out,g_out,b_out}; end
            if(!model_valid[2] || out_ready) model_valid={model_valid[1:0],in_valid};
        end
    end

    task matrix;
        input signed [15:0] a,b,c,d,e,f,g,h,i;
        begin c00=a;c01=b;c02=c;c10=d;c11=e;c12=f;c20=g;c21=h;c22=i; end
    endtask
    task send_pixel;
        input [11:0] r,g,b;
        input sof;
        input random_flow;
        integer accepted;
        begin
            @(negedge clk);
            if(random_flow) begin
                in_valid=0; out_ready=($random & 3)!=0;
                if(($random & 3)==0) @(negedge clk);
            end
            r_in=r;g_in=g;b_in=b;in_sof=sof;in_valid=1;
            out_ready=random_flow ? (($random & 3)!=0) : 1;
            accepted=0;
            while(!accepted) begin
                @(posedge clk); if(in_ready) accepted=1;
                if(!accepted) begin @(negedge clk); out_ready=($random & 3)!=0; end
            end
        end
    endtask
    task drain;
        begin
            @(negedge clk); in_valid=0;in_sof=0;out_ready=1;
            repeat(5) @(negedge clk);
            if(rd!=wr || out_valid !== 0) begin errors=errors+1; $display("ERROR drain sent=%0d received=%0d",wr,rd); end
        end
    endtask
    integer i,j;
    initial begin
        rst_n=0;in_valid=0;in_sof=0;out_ready=0;r_in=0;g_in=0;b_in=0;
        matrix(4096,0,0,0,4096,0,0,0,4096);
        repeat(3) @(negedge clk); rst_n=1;
        $display("TEST identity");
        send_pixel(0,0,0,1,0); send_pixel(4095,4095,4095,0,0);
        send_pixel(4095,2048,1,0,0);
        for(i=0;i<256;i=i+1) send_pixel($random,$random,$random,i==0,0);
        drain;
        $display("TEST channel swap");
        matrix(0,0,4096,0,4096,0,4096,0,0);
        send_pixel(123,456,789,1,0); drain;
        $display("TEST mixed signed coefficients");
        matrix(5120,-614,-410,-410,4915,-410,-205,-819,5120);
        for(i=0;i<512;i=i+1) send_pixel($random,$random,$random,i==0,1);
        drain;
        $display("TEST saturation and signed extremes");
        matrix(32767,32767,32767,-32768,-32768,-32768,4096,0,0);
        send_pixel(4095,4095,4095,1,0);send_pixel(0,0,0,0,0);
        send_pixel(1,1,1,0,0);drain;
        $display("TEST rounding boundaries");
        matrix(2047,0,0,2048,0,0,2049,0,0);
        send_pixel(1,0,0,1,0);send_pixel(3,0,0,0,0);drain;
        matrix(4096,2047,0,4096,2048,0,4096,2049,0);
        send_pixel(4094,1,0,1,0);send_pixel(4095,1,0,0,0);drain;
        $display("TEST random matrices and RGB with random flow");
        for(j=0;j<100;j=j+1) begin
            matrix($random,$random,$random,$random,$random,$random,$random,$random,$random);
            for(i=0;i<100;i=i+1) send_pixel($random,$random,$random,i==0,1);
            drain;
        end
        $display("Pixels sent=%0d checked=%0d stalls=%0d errors=%0d",wr,rd,stalls,errors);
        if(errors==0 && wr==rd && stalls>0) $display("ALL TESTS PASSED");
        else $display("TEST FAILED");
        $finish;
    end
    initial begin #2000000; $display("ERROR timeout"); $finish; end
endmodule
