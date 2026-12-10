`timescale 1ns/1ps
module tb_AWB;
parameter FULL_SIZE_TEST = 1;
reg clk=0; always #2.5 clk=~clk;
reg rst_n=0;
reg [11:0] r_in=0,g_in=0,b_in=0;
reg in_valid=0,in_sof=0,out_ready=0;
reg [2:0] img_size=0;
reg [20:0] img_pixels=21'd65536;
wire in_ready,out_valid,out_sof;
wire [11:0] r_out,g_out,b_out;
AWB dut (.clk(clk),.rst_n(rst_n),.r_in(r_in),.g_in(g_in),.b_in(b_in),.in_valid(in_valid),.in_ready(in_ready),.in_sof(in_sof),.img_pixels(img_pixels),.r_out(r_out),.g_out(g_out),.b_out(b_out),.out_valid(out_valid),.out_ready(out_ready),.out_sof(out_sof));
integer errors=0, total=0, frames=0, sent=0, received=0;
integer seed=12345;
reg [36:0] expected [0:2073599];
reg [15:0] gr=16'h1000,gb=16'h1000;
reg [32:0] sr=0,sg=0,sb=0;
integer n=65536, expected_gap=0;
reg blocked=0;
reg [36:0] held;
reg [15:0] next_r,next_b;
reg random_ready=0;
function [11:0] apply_gain;
 input [11:0] x; input [15:0] gain;
 reg [27:0] p;
 begin p=x*gain; apply_gain=(|p[27:24])?12'hfff:p[23:12]; end
endfunction
function [15:0] gain_model;
 input [32:0] g,c; input [15:0] old;
 reg [44:0] q;
 begin if(c==0) gain_model=old; else begin q={g,12'b0}/c; gain_model=(|q[44:16])?16'hffff:q[15:0]; end end
endfunction
// Monitor samples pre-NBA values at the transfer edge.
always @(posedge clk) begin
 if(rst_n) begin
  if(blocked && (out_valid !== 1'b1 || {out_sof,r_out,g_out,b_out} !== held)) begin errors=errors+1; $display("FAIL output changed during stall"); end
  blocked=out_valid && !out_ready; held={out_sof,r_out,g_out,b_out};
  if(in_valid && in_ready) begin
   if(sent>=n) begin $display("FAIL extra input"); $finish; end
   expected[sent]={in_sof,apply_gain(r_in,gr),g_in,apply_gain(b_in,gb)};
   if(r_in>=64 && r_in<=4000 && g_in>=64 && g_in<=4000 && b_in>=64 && b_in<=4000) begin sr=sr+r_in; sg=sg+g_in; sb=sb+b_in; end
   sent=sent+1;
  end
  if(out_valid && out_ready) begin
   if(received>=sent) begin $display("FAIL unexpected output"); $finish; end
   if({out_sof,r_out,g_out,b_out} !== expected[received]) begin
    if(errors<20) $display("FAIL frame=%0d pixel=%0d got=%h expected=%h",frames,received,{out_sof,r_out,g_out,b_out},expected[received]);
    errors=errors+1;
   end
   received=received+1; total=total+1;
  end
 end
end
// Drive ready on falling edges; source also changes only on falling edges.
always @(negedge clk) begin
 if(!rst_n) out_ready=0;
 else if(random_ready) out_ready=($unsigned($random(seed))%10<7);
 else out_ready=1;
end
task run_frame;
 input [2:0] size_code; input integer mode; input integer stalls;
 integer i, wait_cycles, old_errors;
 reg [11:0] r,g,b;
 begin
  @(negedge clk); img_size=size_code; random_ready=stalls!=0;
  case(size_code) 0:n=65536;1:n=262144;2:n=307200;3:n=921600;4:n=2073600;endcase
  img_pixels=n;
  sent=0;received=0;sr=0;sg=0;sb=0;old_errors=errors;
  for(i=0;i<n;i=i+1) begin
   case(mode)
    0: begin r=800;g=1000;b=400;end
    1: begin r=2000;g=1000;b=500;end
    2: begin // thresholds, rejected pixels, saturation, nonuniform endpoints
     case(i%8)
      0:begin r=64;g=4000;b=64;end
      1:begin r=63;g=1000;b=1000;end
      2:begin r=1000;g=4001;b=1000;end
      3:begin r=4095;g=4095;b=4095;end
      4:begin r=4000;g=64;b=4000;end
      5:begin r=1000;g=1000;b=0;end
      6:begin r=100;g=3000;b=100;end
      7:begin r=500;g=2000;b=700;end
     endcase
     if(i==0 || i==n-1) begin r=123;g=2345;b=345;end
    end
    3:begin r=0;g=4095;b=63;end // no selected pixels
    4:begin r=64;g=4000;b=64;end // gain overflow
    default:begin r=$random(seed);g=$random(seed);b=$random(seed);end
   endcase
   if(stalls) begin
    while($unsigned($random(seed))%10<3) begin in_valid=0;in_sof=0;@(negedge clk);end
   end
   r_in=r;g_in=g;b_in=b;in_sof=(i==0);in_valid=1;
   @(posedge clk); while(in_ready!==1'b1) @(posedge clk);
   @(negedge clk);
  end
  in_valid=0;in_sof=0;random_ready=0;
  next_r=gain_model(sg,sr,gr);next_b=gain_model(sg,sb,gb);
  expected_gap=(sr==0?2:48)+(sb==0?2:48)+1;
  // At this falling edge the last accepted pixel has entered DIV_R.
  // Count all cycles outside COLLECT, regardless of downstream ready.
  wait_cycles=0;
  while(dut.state!==2'd0) begin
   @(posedge clk); wait_cycles=wait_cycles+1;
   @(negedge clk);
   if(wait_cycles>110) begin $display("FAIL gain update timeout");$finish;end
  end
  if(wait_cycles!=expected_gap) begin errors=errors+1;$display("FAIL stall cycles=%0d expected=%0d",wait_cycles,expected_gap);end
  if(dut.acc_r!==sr || dut.acc_g!==sg || dut.acc_b!==sb) begin errors=errors+1;$display("FAIL accumulator mismatch");end
  if(dut.r_gain!==next_r || dut.b_gain!==next_b) begin errors=errors+1;$display("FAIL gain got=%h/%h expected=%h/%h",dut.r_gain,dut.b_gain,next_r,next_b);end
  gr=next_r;gb=next_b;
  wait_cycles=0;
  while(received<n && wait_cycles<20) begin @(negedge clk);wait_cycles=wait_cycles+1;end
  if(received!=n || sent!=n) begin errors=errors+1;$display("FAIL pixel count sent=%0d received=%0d expected=%0d",sent,received,n);end
  repeat(3) @(negedge clk);
  frames=frames+1;
  $display("Frame %0d size=%0d pixels=%0d next_gain=%h/%h errors=%0d",frames,size_code,n,gr,gb,errors-old_errors);
 end
endtask
initial begin
 repeat(4) @(negedge clk); rst_n=1;
 @(negedge clk);
 if(dut.r_gain!==16'h1000 || dut.b_gain!==16'h1000) begin errors=errors+1;$display("FAIL reset gain");end
 run_frame(0,0,0);run_frame(0,0,0);run_frame(0,1,1);
 run_frame(0,2,1);run_frame(0,3,1);run_frame(0,4,0);run_frame(0,2,1);
 if(FULL_SIZE_TEST) begin run_frame(1,5,0);run_frame(2,5,0);run_frame(3,5,0);run_frame(4,5,0);end
 $display("Frames=%0d Pixels checked=%0d Errors=%0d",frames,total,errors);
 if(errors==0) $display("ALL TESTS PASSED");else $display("TEST FAILED");
 $finish;
end
initial begin #100000000; $display("FAIL global timeout");$finish;end
endmodule
