//==================================================
// tb_DN_top.v - Verilog-2001, self-checking integration TB
// No timescale directive: VCS -timescale=1ns/1ps
// Default: two 256x256 frames without a reset between them.
// +SIZE=0..4  +ONE_FRAME  +ALL_SIZES  +WAVE  +VERBOSE
// +WAVE dumps only the initial 2000 clocks (avoid huge VCD).
// Input: first 3 rows column-major, then remaining rows row-major.
// Output: raster scan, zero padding is included in the filter weights.
//==================================================
module tb_DN_top;
reg clk, rst_n, in_valid, out_ready;
reg [11:0] pixel_in;
reg [2:0] img_size;
wire [47:0] sram_rdata_DN, sram_wdata_DN;
wire [10:0] sram_addr_DN;
wire sram_wen_DN, in_ready, out_valid;
wire [11:0] pixel_out;

DN_top dut (
    .clk(clk), .rst_n(rst_n), .in_valid(in_valid),
    .out_ready(out_ready), .pixel_in(pixel_in), .img_size(img_size),
    .sram_rdata_DN(sram_rdata_DN), .pixel_out(pixel_out),
    .in_ready(in_ready), .out_valid(out_valid),
    .sram_wdata_DN(sram_wdata_DN), .sram_wen_DN(sram_wen_DN),
    .sram_addr_DN(sram_addr_DN)
);

// External 1920 x 48 SRAM: async read, rising-edge active-low write.
// Memory is intentionally not initialized or cleared between frames.
reg [47:0] sram_mem [0:1919];
assign sram_rdata_DN = sram_mem[sram_addr_DN];
always @(posedge clk) begin
    if (rst_n && !sram_wen_DN)
        sram_mem[sram_addr_DN] <= sram_wdata_DN;
end

initial clk = 1'b0;
always #2.5 clk = ~clk;

reg [7:0] range_ref [0:4095];
integer frame_id, total_pixels, size_sel, s;
reg [31:0] rng;

// Independent formula-derived reference, generated offline with Python:
// round(255 * exp(-d*d / 80000)). No DUT LUT access or real math needed.
task init_range_ref;
    integer k;
    begin
        for (k = 0; k <= 12; k = k + 1) range_ref[k] = 8'd255;
        for (k = 13; k <= 21; k = k + 1) range_ref[k] = 8'd254;
        for (k = 22; k <= 28; k = k + 1) range_ref[k] = 8'd253;
        for (k = 29; k <= 33; k = k + 1) range_ref[k] = 8'd252;
        for (k = 34; k <= 37; k = k + 1) range_ref[k] = 8'd251;
        for (k = 38; k <= 41; k = k + 1) range_ref[k] = 8'd250;
        for (k = 42; k <= 45; k = k + 1) range_ref[k] = 8'd249;
        for (k = 46; k <= 48; k = k + 1) range_ref[k] = 8'd248;
        for (k = 49; k <= 52; k = k + 1) range_ref[k] = 8'd247;
        for (k = 53; k <= 55; k = k + 1) range_ref[k] = 8'd246;
        for (k = 56; k <= 57; k = k + 1) range_ref[k] = 8'd245;
        for (k = 58; k <= 60; k = k + 1) range_ref[k] = 8'd244;
        for (k = 61; k <= 63; k = k + 1) range_ref[k] = 8'd243;
        for (k = 64; k <= 65; k = k + 1) range_ref[k] = 8'd242;
        for (k = 66; k <= 68; k = k + 1) range_ref[k] = 8'd241;
        for (k = 69; k <= 70; k = k + 1) range_ref[k] = 8'd240;
        for (k = 71; k <= 73; k = k + 1) range_ref[k] = 8'd239;
        for (k = 74; k <= 75; k = k + 1) range_ref[k] = 8'd238;
        for (k = 76; k <= 77; k = k + 1) range_ref[k] = 8'd237;
        for (k = 78; k <= 79; k = k + 1) range_ref[k] = 8'd236;
        for (k = 80; k <= 81; k = k + 1) range_ref[k] = 8'd235;
        for (k = 82; k <= 83; k = k + 1) range_ref[k] = 8'd234;
        for (k = 84; k <= 85; k = k + 1) range_ref[k] = 8'd233;
        for (k = 86; k <= 87; k = k + 1) range_ref[k] = 8'd232;
        for (k = 88; k <= 89; k = k + 1) range_ref[k] = 8'd231;
        for (k = 90; k <= 91; k = k + 1) range_ref[k] = 8'd230;
        for (k = 92; k <= 93; k = k + 1) range_ref[k] = 8'd229;
        for (k = 94; k <= 95; k = k + 1) range_ref[k] = 8'd228;
        for (k = 96; k <= 97; k = k + 1) range_ref[k] = 8'd227;
        for (k = 98; k <= 99; k = k + 1) range_ref[k] = 8'd226;
        for (k = 100; k <= 100; k = k + 1) range_ref[k] = 8'd225;
        for (k = 101; k <= 102; k = k + 1) range_ref[k] = 8'd224;
        for (k = 103; k <= 104; k = k + 1) range_ref[k] = 8'd223;
        for (k = 105; k <= 106; k = k + 1) range_ref[k] = 8'd222;
        for (k = 107; k <= 107; k = k + 1) range_ref[k] = 8'd221;
        for (k = 108; k <= 109; k = k + 1) range_ref[k] = 8'd220;
        for (k = 110; k <= 111; k = k + 1) range_ref[k] = 8'd219;
        for (k = 112; k <= 112; k = k + 1) range_ref[k] = 8'd218;
        for (k = 113; k <= 114; k = k + 1) range_ref[k] = 8'd217;
        for (k = 115; k <= 116; k = k + 1) range_ref[k] = 8'd216;
        for (k = 117; k <= 117; k = k + 1) range_ref[k] = 8'd215;
        for (k = 118; k <= 119; k = k + 1) range_ref[k] = 8'd214;
        for (k = 120; k <= 120; k = k + 1) range_ref[k] = 8'd213;
        for (k = 121; k <= 122; k = k + 1) range_ref[k] = 8'd212;
        for (k = 123; k <= 123; k = k + 1) range_ref[k] = 8'd211;
        for (k = 124; k <= 125; k = k + 1) range_ref[k] = 8'd210;
        for (k = 126; k <= 126; k = k + 1) range_ref[k] = 8'd209;
        for (k = 127; k <= 128; k = k + 1) range_ref[k] = 8'd208;
        for (k = 129; k <= 129; k = k + 1) range_ref[k] = 8'd207;
        for (k = 130; k <= 131; k = k + 1) range_ref[k] = 8'd206;
        for (k = 132; k <= 132; k = k + 1) range_ref[k] = 8'd205;
        for (k = 133; k <= 134; k = k + 1) range_ref[k] = 8'd204;
        for (k = 135; k <= 135; k = k + 1) range_ref[k] = 8'd203;
        for (k = 136; k <= 137; k = k + 1) range_ref[k] = 8'd202;
        for (k = 138; k <= 138; k = k + 1) range_ref[k] = 8'd201;
        for (k = 139; k <= 140; k = k + 1) range_ref[k] = 8'd200;
        for (k = 141; k <= 141; k = k + 1) range_ref[k] = 8'd199;
        for (k = 142; k <= 142; k = k + 1) range_ref[k] = 8'd198;
        for (k = 143; k <= 144; k = k + 1) range_ref[k] = 8'd197;
        for (k = 145; k <= 145; k = k + 1) range_ref[k] = 8'd196;
        for (k = 146; k <= 147; k = k + 1) range_ref[k] = 8'd195;
        for (k = 148; k <= 148; k = k + 1) range_ref[k] = 8'd194;
        for (k = 149; k <= 149; k = k + 1) range_ref[k] = 8'd193;
        for (k = 150; k <= 151; k = k + 1) range_ref[k] = 8'd192;
        for (k = 152; k <= 152; k = k + 1) range_ref[k] = 8'd191;
        for (k = 153; k <= 154; k = k + 1) range_ref[k] = 8'd190;
        for (k = 155; k <= 155; k = k + 1) range_ref[k] = 8'd189;
        for (k = 156; k <= 156; k = k + 1) range_ref[k] = 8'd188;
        for (k = 157; k <= 158; k = k + 1) range_ref[k] = 8'd187;
        for (k = 159; k <= 159; k = k + 1) range_ref[k] = 8'd186;
        for (k = 160; k <= 160; k = k + 1) range_ref[k] = 8'd185;
        for (k = 161; k <= 162; k = k + 1) range_ref[k] = 8'd184;
        for (k = 163; k <= 163; k = k + 1) range_ref[k] = 8'd183;
        for (k = 164; k <= 164; k = k + 1) range_ref[k] = 8'd182;
        for (k = 165; k <= 166; k = k + 1) range_ref[k] = 8'd181;
        for (k = 167; k <= 167; k = k + 1) range_ref[k] = 8'd180;
        for (k = 168; k <= 168; k = k + 1) range_ref[k] = 8'd179;
        for (k = 169; k <= 170; k = k + 1) range_ref[k] = 8'd178;
        for (k = 171; k <= 171; k = k + 1) range_ref[k] = 8'd177;
        for (k = 172; k <= 172; k = k + 1) range_ref[k] = 8'd176;
        for (k = 173; k <= 174; k = k + 1) range_ref[k] = 8'd175;
        for (k = 175; k <= 175; k = k + 1) range_ref[k] = 8'd174;
        for (k = 176; k <= 176; k = k + 1) range_ref[k] = 8'd173;
        for (k = 177; k <= 178; k = k + 1) range_ref[k] = 8'd172;
        for (k = 179; k <= 179; k = k + 1) range_ref[k] = 8'd171;
        for (k = 180; k <= 180; k = k + 1) range_ref[k] = 8'd170;
        for (k = 181; k <= 182; k = k + 1) range_ref[k] = 8'd169;
        for (k = 183; k <= 183; k = k + 1) range_ref[k] = 8'd168;
        for (k = 184; k <= 184; k = k + 1) range_ref[k] = 8'd167;
        for (k = 185; k <= 185; k = k + 1) range_ref[k] = 8'd166;
        for (k = 186; k <= 187; k = k + 1) range_ref[k] = 8'd165;
        for (k = 188; k <= 188; k = k + 1) range_ref[k] = 8'd164;
        for (k = 189; k <= 189; k = k + 1) range_ref[k] = 8'd163;
        for (k = 190; k <= 191; k = k + 1) range_ref[k] = 8'd162;
        for (k = 192; k <= 192; k = k + 1) range_ref[k] = 8'd161;
        for (k = 193; k <= 193; k = k + 1) range_ref[k] = 8'd160;
        for (k = 194; k <= 195; k = k + 1) range_ref[k] = 8'd159;
        for (k = 196; k <= 196; k = k + 1) range_ref[k] = 8'd158;
        for (k = 197; k <= 197; k = k + 1) range_ref[k] = 8'd157;
        for (k = 198; k <= 198; k = k + 1) range_ref[k] = 8'd156;
        for (k = 199; k <= 200; k = k + 1) range_ref[k] = 8'd155;
        for (k = 201; k <= 201; k = k + 1) range_ref[k] = 8'd154;
        for (k = 202; k <= 202; k = k + 1) range_ref[k] = 8'd153;
        for (k = 203; k <= 204; k = k + 1) range_ref[k] = 8'd152;
        for (k = 205; k <= 205; k = k + 1) range_ref[k] = 8'd151;
        for (k = 206; k <= 206; k = k + 1) range_ref[k] = 8'd150;
        for (k = 207; k <= 207; k = k + 1) range_ref[k] = 8'd149;
        for (k = 208; k <= 209; k = k + 1) range_ref[k] = 8'd148;
        for (k = 210; k <= 210; k = k + 1) range_ref[k] = 8'd147;
        for (k = 211; k <= 211; k = k + 1) range_ref[k] = 8'd146;
        for (k = 212; k <= 213; k = k + 1) range_ref[k] = 8'd145;
        for (k = 214; k <= 214; k = k + 1) range_ref[k] = 8'd144;
        for (k = 215; k <= 215; k = k + 1) range_ref[k] = 8'd143;
        for (k = 216; k <= 217; k = k + 1) range_ref[k] = 8'd142;
        for (k = 218; k <= 218; k = k + 1) range_ref[k] = 8'd141;
        for (k = 219; k <= 219; k = k + 1) range_ref[k] = 8'd140;
        for (k = 220; k <= 220; k = k + 1) range_ref[k] = 8'd139;
        for (k = 221; k <= 222; k = k + 1) range_ref[k] = 8'd138;
        for (k = 223; k <= 223; k = k + 1) range_ref[k] = 8'd137;
        for (k = 224; k <= 224; k = k + 1) range_ref[k] = 8'd136;
        for (k = 225; k <= 226; k = k + 1) range_ref[k] = 8'd135;
        for (k = 227; k <= 227; k = k + 1) range_ref[k] = 8'd134;
        for (k = 228; k <= 228; k = k + 1) range_ref[k] = 8'd133;
        for (k = 229; k <= 230; k = k + 1) range_ref[k] = 8'd132;
        for (k = 231; k <= 231; k = k + 1) range_ref[k] = 8'd131;
        for (k = 232; k <= 232; k = k + 1) range_ref[k] = 8'd130;
        for (k = 233; k <= 234; k = k + 1) range_ref[k] = 8'd129;
        for (k = 235; k <= 235; k = k + 1) range_ref[k] = 8'd128;
        for (k = 236; k <= 236; k = k + 1) range_ref[k] = 8'd127;
        for (k = 237; k <= 238; k = k + 1) range_ref[k] = 8'd126;
        for (k = 239; k <= 239; k = k + 1) range_ref[k] = 8'd125;
        for (k = 240; k <= 240; k = k + 1) range_ref[k] = 8'd124;
        for (k = 241; k <= 242; k = k + 1) range_ref[k] = 8'd123;
        for (k = 243; k <= 243; k = k + 1) range_ref[k] = 8'd122;
        for (k = 244; k <= 244; k = k + 1) range_ref[k] = 8'd121;
        for (k = 245; k <= 246; k = k + 1) range_ref[k] = 8'd120;
        for (k = 247; k <= 247; k = k + 1) range_ref[k] = 8'd119;
        for (k = 248; k <= 248; k = k + 1) range_ref[k] = 8'd118;
        for (k = 249; k <= 250; k = k + 1) range_ref[k] = 8'd117;
        for (k = 251; k <= 251; k = k + 1) range_ref[k] = 8'd116;
        for (k = 252; k <= 253; k = k + 1) range_ref[k] = 8'd115;
        for (k = 254; k <= 254; k = k + 1) range_ref[k] = 8'd114;
        for (k = 255; k <= 255; k = k + 1) range_ref[k] = 8'd113;
        for (k = 256; k <= 257; k = k + 1) range_ref[k] = 8'd112;
        for (k = 258; k <= 258; k = k + 1) range_ref[k] = 8'd111;
        for (k = 259; k <= 260; k = k + 1) range_ref[k] = 8'd110;
        for (k = 261; k <= 261; k = k + 1) range_ref[k] = 8'd109;
        for (k = 262; k <= 262; k = k + 1) range_ref[k] = 8'd108;
        for (k = 263; k <= 264; k = k + 1) range_ref[k] = 8'd107;
        for (k = 265; k <= 265; k = k + 1) range_ref[k] = 8'd106;
        for (k = 266; k <= 267; k = k + 1) range_ref[k] = 8'd105;
        for (k = 268; k <= 268; k = k + 1) range_ref[k] = 8'd104;
        for (k = 269; k <= 270; k = k + 1) range_ref[k] = 8'd103;
        for (k = 271; k <= 271; k = k + 1) range_ref[k] = 8'd102;
        for (k = 272; k <= 272; k = k + 1) range_ref[k] = 8'd101;
        for (k = 273; k <= 274; k = k + 1) range_ref[k] = 8'd100;
        for (k = 275; k <= 275; k = k + 1) range_ref[k] = 8'd99;
        for (k = 276; k <= 277; k = k + 1) range_ref[k] = 8'd98;
        for (k = 278; k <= 278; k = k + 1) range_ref[k] = 8'd97;
        for (k = 279; k <= 280; k = k + 1) range_ref[k] = 8'd96;
        for (k = 281; k <= 281; k = k + 1) range_ref[k] = 8'd95;
        for (k = 282; k <= 283; k = k + 1) range_ref[k] = 8'd94;
        for (k = 284; k <= 284; k = k + 1) range_ref[k] = 8'd93;
        for (k = 285; k <= 286; k = k + 1) range_ref[k] = 8'd92;
        for (k = 287; k <= 287; k = k + 1) range_ref[k] = 8'd91;
        for (k = 288; k <= 289; k = k + 1) range_ref[k] = 8'd90;
        for (k = 290; k <= 290; k = k + 1) range_ref[k] = 8'd89;
        for (k = 291; k <= 292; k = k + 1) range_ref[k] = 8'd88;
        for (k = 293; k <= 294; k = k + 1) range_ref[k] = 8'd87;
        for (k = 295; k <= 295; k = k + 1) range_ref[k] = 8'd86;
        for (k = 296; k <= 297; k = k + 1) range_ref[k] = 8'd85;
        for (k = 298; k <= 298; k = k + 1) range_ref[k] = 8'd84;
        for (k = 299; k <= 300; k = k + 1) range_ref[k] = 8'd83;
        for (k = 301; k <= 302; k = k + 1) range_ref[k] = 8'd82;
        for (k = 303; k <= 303; k = k + 1) range_ref[k] = 8'd81;
        for (k = 304; k <= 305; k = k + 1) range_ref[k] = 8'd80;
        for (k = 306; k <= 307; k = k + 1) range_ref[k] = 8'd79;
        for (k = 308; k <= 308; k = k + 1) range_ref[k] = 8'd78;
        for (k = 309; k <= 310; k = k + 1) range_ref[k] = 8'd77;
        for (k = 311; k <= 312; k = k + 1) range_ref[k] = 8'd76;
        for (k = 313; k <= 313; k = k + 1) range_ref[k] = 8'd75;
        for (k = 314; k <= 315; k = k + 1) range_ref[k] = 8'd74;
        for (k = 316; k <= 317; k = k + 1) range_ref[k] = 8'd73;
        for (k = 318; k <= 318; k = k + 1) range_ref[k] = 8'd72;
        for (k = 319; k <= 320; k = k + 1) range_ref[k] = 8'd71;
        for (k = 321; k <= 322; k = k + 1) range_ref[k] = 8'd70;
        for (k = 323; k <= 324; k = k + 1) range_ref[k] = 8'd69;
        for (k = 325; k <= 326; k = k + 1) range_ref[k] = 8'd68;
        for (k = 327; k <= 327; k = k + 1) range_ref[k] = 8'd67;
        for (k = 328; k <= 329; k = k + 1) range_ref[k] = 8'd66;
        for (k = 330; k <= 331; k = k + 1) range_ref[k] = 8'd65;
        for (k = 332; k <= 333; k = k + 1) range_ref[k] = 8'd64;
        for (k = 334; k <= 335; k = k + 1) range_ref[k] = 8'd63;
        for (k = 336; k <= 337; k = k + 1) range_ref[k] = 8'd62;
        for (k = 338; k <= 339; k = k + 1) range_ref[k] = 8'd61;
        for (k = 340; k <= 341; k = k + 1) range_ref[k] = 8'd60;
        for (k = 342; k <= 343; k = k + 1) range_ref[k] = 8'd59;
        for (k = 344; k <= 345; k = k + 1) range_ref[k] = 8'd58;
        for (k = 346; k <= 347; k = k + 1) range_ref[k] = 8'd57;
        for (k = 348; k <= 349; k = k + 1) range_ref[k] = 8'd56;
        for (k = 350; k <= 351; k = k + 1) range_ref[k] = 8'd55;
        for (k = 352; k <= 353; k = k + 1) range_ref[k] = 8'd54;
        for (k = 354; k <= 355; k = k + 1) range_ref[k] = 8'd53;
        for (k = 356; k <= 357; k = k + 1) range_ref[k] = 8'd52;
        for (k = 358; k <= 359; k = k + 1) range_ref[k] = 8'd51;
        for (k = 360; k <= 362; k = k + 1) range_ref[k] = 8'd50;
        for (k = 363; k <= 364; k = k + 1) range_ref[k] = 8'd49;
        for (k = 365; k <= 366; k = k + 1) range_ref[k] = 8'd48;
        for (k = 367; k <= 368; k = k + 1) range_ref[k] = 8'd47;
        for (k = 369; k <= 371; k = k + 1) range_ref[k] = 8'd46;
        for (k = 372; k <= 373; k = k + 1) range_ref[k] = 8'd45;
        for (k = 374; k <= 376; k = k + 1) range_ref[k] = 8'd44;
        for (k = 377; k <= 378; k = k + 1) range_ref[k] = 8'd43;
        for (k = 379; k <= 381; k = k + 1) range_ref[k] = 8'd42;
        for (k = 382; k <= 383; k = k + 1) range_ref[k] = 8'd41;
        for (k = 384; k <= 386; k = k + 1) range_ref[k] = 8'd40;
        for (k = 387; k <= 388; k = k + 1) range_ref[k] = 8'd39;
        for (k = 389; k <= 391; k = k + 1) range_ref[k] = 8'd38;
        for (k = 392; k <= 394; k = k + 1) range_ref[k] = 8'd37;
        for (k = 395; k <= 397; k = k + 1) range_ref[k] = 8'd36;
        for (k = 398; k <= 400; k = k + 1) range_ref[k] = 8'd35;
        for (k = 401; k <= 402; k = k + 1) range_ref[k] = 8'd34;
        for (k = 403; k <= 405; k = k + 1) range_ref[k] = 8'd33;
        for (k = 406; k <= 409; k = k + 1) range_ref[k] = 8'd32;
        for (k = 410; k <= 412; k = k + 1) range_ref[k] = 8'd31;
        for (k = 413; k <= 415; k = k + 1) range_ref[k] = 8'd30;
        for (k = 416; k <= 418; k = k + 1) range_ref[k] = 8'd29;
        for (k = 419; k <= 422; k = k + 1) range_ref[k] = 8'd28;
        for (k = 423; k <= 425; k = k + 1) range_ref[k] = 8'd27;
        for (k = 426; k <= 429; k = k + 1) range_ref[k] = 8'd26;
        for (k = 430; k <= 432; k = k + 1) range_ref[k] = 8'd25;
        for (k = 433; k <= 436; k = k + 1) range_ref[k] = 8'd24;
        for (k = 437; k <= 440; k = k + 1) range_ref[k] = 8'd23;
        for (k = 441; k <= 444; k = k + 1) range_ref[k] = 8'd22;
        for (k = 445; k <= 449; k = k + 1) range_ref[k] = 8'd21;
        for (k = 450; k <= 453; k = k + 1) range_ref[k] = 8'd20;
        for (k = 454; k <= 458; k = k + 1) range_ref[k] = 8'd19;
        for (k = 459; k <= 462; k = k + 1) range_ref[k] = 8'd18;
        for (k = 463; k <= 468; k = k + 1) range_ref[k] = 8'd17;
        for (k = 469; k <= 473; k = k + 1) range_ref[k] = 8'd16;
        for (k = 474; k <= 478; k = k + 1) range_ref[k] = 8'd15;
        for (k = 479; k <= 484; k = k + 1) range_ref[k] = 8'd14;
        for (k = 485; k <= 491; k = k + 1) range_ref[k] = 8'd13;
        for (k = 492; k <= 497; k = k + 1) range_ref[k] = 8'd12;
        for (k = 498; k <= 505; k = k + 1) range_ref[k] = 8'd11;
        for (k = 506; k <= 513; k = k + 1) range_ref[k] = 8'd10;
        for (k = 514; k <= 521; k = k + 1) range_ref[k] = 8'd9;
        for (k = 522; k <= 531; k = k + 1) range_ref[k] = 8'd8;
        for (k = 532; k <= 541; k = k + 1) range_ref[k] = 8'd7;
        for (k = 542; k <= 554; k = k + 1) range_ref[k] = 8'd6;
        for (k = 555; k <= 568; k = k + 1) range_ref[k] = 8'd5;
        for (k = 569; k <= 585; k = k + 1) range_ref[k] = 8'd4;
        for (k = 586; k <= 608; k = k + 1) range_ref[k] = 8'd3;
        for (k = 609; k <= 640; k = k + 1) range_ref[k] = 8'd2;
        for (k = 641; k <= 706; k = k + 1) range_ref[k] = 8'd1;
        for (k = 707; k <= 4095; k = k + 1) range_ref[k] = 8'd0;
    end
endtask

// Deterministic independent image generator. Coordinates outside frame = 0.
// pattern 0: dark flat field (makes zero-padding effects visible).
// pattern 1: Bayer-dependent levels, edges, gradients, and extreme impulses.
function [11:0] sample;
    input integer r, c, h, w, pattern;
    integer v;
    begin
        if ((r < 0) || (c < 0) || (r >= h) || (c >= w))
            sample = 12'd0;
        else if (pattern == 0)
            sample = 12'd100;
        else begin
            v = 200 + ((r*17 + c*23 + (r*c)%113)%500);
            if (c >= w/2) v = v + 1700;
            if ((r%2 == 0) && (c%2 == 0)) v = v + 120;
            if ((r%2 == 1) && (c%2 == 1)) v = v + 240;
            if ((r*31 + c*13)%97 == 0) v = 4095;
            else if ((r*19 + c*29)%89 == 0) v = 0;
            sample = v;
        end
    end
endfunction

function [7:0] spatial;
    input integer d2;
    begin
        case (d2)
            0: spatial = 8'd255;
            2: spatial = 8'd164;
            4: spatial = 8'd105;
            8: spatial = 8'd43;
            default: spatial = 8'd0;
        endcase
    end
endfunction

// Independent coordinate-based Golden Model; 64-bit unsigned arithmetic.
// Wr is spatial, Ws is range, following the DUT naming.
task golden;
    input integer r, c, h, w, pattern;
    output [155:0] ew;
    output [103:0] er, es;
    output [31:0] en;
    output [19:0] ed;
    output [11:0] eq;
    integer dy, dx, lane, delta, center;
    reg [11:0] px;
    reg [7:0] sw, rw;
    reg [63:0] num, den, weight;
    begin
        ew = 0; er = 0; es = 0; num = 0; den = 0; lane = 0;
        center = sample(r,c,h,w,pattern);
        for (dy = -2; dy <= 2; dy = dy + 1) begin
            for (dx = -2; dx <= 2; dx = dx + 1) begin
                if ((((r+c)%2 == 1) && ((dy+dx)%2 == 0)) ||
                    (((r+c)%2 == 0) && (dy%2 == 0) && (dx%2 == 0))) begin
                    px = sample(r+dy,c+dx,h,w,pattern);
                    delta = px;
                    delta = delta - center;
                    if (delta < 0) delta = -delta;
                    sw = spatial(dy*dy + dx*dx);
                    rw = range_ref[delta];
                    ew[12*lane +: 12] = px;
                    er[8*lane +: 8] = sw;
                    es[8*lane +: 8] = rw;
                    weight = sw * rw;
                    num = num + weight * px;
                    den = den + weight;
                    lane = lane + 1;
                end
            end
        end
        en = num; ed = den;
        if (den == 0) eq = 0;
        else eq = num / den;
    end
endtask

// SRAM expected write: first two rows use the upper 48 bits of linebuffer;
// subsequent rows store its lower 48 bits. Every real column writes once.
function [47:0] expected_sram;
    input integer r, c, h, w, pattern;
    begin
        if (r == 0)
            expected_sram = {sample(0,c,h,w,pattern),sample(1,c,h,w,pattern),
                             sample(2,c,h,w,pattern),12'd0};
        else if (r == 1)
            expected_sram = {sample(0,c,h,w,pattern),sample(1,c,h,w,pattern),
                             sample(2,c,h,w,pattern),sample(3,c,h,w,pattern)};
        else
            expected_sram = {sample(r-1,c,h,w,pattern),sample(r,c,h,w,pattern),
                             sample(r+1,c,h,w,pattern),sample(r+2,c,h,w,pattern)};
    end
endfunction

task fail;
    input [8*96-1:0] reason;
    begin
        $display("FAIL frame=%0d time=%0t: %0s",frame_id,$time,reason);
        $display("  center=(%0d,%0d) buffer_state=%0d controller_state=%0d", 
                 dut.row_cen_cnt,dut.col_cen_cnt,dut.u_DN_buffer_0.state,
                 dut.u_DN_controller_0.state);
        $finish;
    end
endtask

// Drive on falling edges; sample the handshake at rising edges before NBA.
// All four checkpoints are aligned with the real sampling edges of the RTL.
task run_frame;
    input integer size_code, pattern;
    integer h,w,n,ic,oc,wc,cycles,quiet,prev_progress;
    integer ir,ij,r,c,wr,wj,stall_count,src_gaps;
    integer weight_starts,cal_starts,div_starts,window_sets,pad_loads;
    integer real_loads,core_starts;
    reg accepted, pending, held_out;
    reg [11:0] held_pixel, eq;
    reg [155:0] ew;
    reg [103:0] er, es;
    reg [31:0] en;
    reg [19:0] ed;
    reg [47:0] ex_sram;
    begin
        case (size_code)
            0: begin h=256; w=256; end
            1: begin h=512; w=512; end
            2: begin h=480; w=640; end
            3: begin h=720; w=1280; end
            4: begin h=1080; w=1920; end
            default: begin h=0; w=0; fail("invalid size code"); end
        endcase
        n=h*w; frame_id=frame_id+1;
        ic=0; oc=0; wc=0; cycles=0; quiet=0; prev_progress=0;
        stall_count=0; src_gaps=0; weight_starts=0; cal_starts=0;
        div_starts=0; window_sets=0; pad_loads=0; real_loads=0; core_starts=0;
        accepted=1; pending=0; held_out=0; held_pixel=0;
        @(negedge clk);
        img_size=size_code; in_valid=0; out_ready=0; pixel_in=0;
        $display("START frame=%0d H=%0d W=%0d pattern=%0d",frame_id,h,w,pattern);
        while (oc < n) begin
            // Update a deterministic pseudo-random sequence.
            rng = {rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
            // Keep valid and data stable until the input is accepted.
            if (accepted || !in_valid) begin
                if (ic < n && rng[2:0] != 3'b000) begin
                    in_valid=1;
                    if (ic < 3*w) begin ir=ic%3; ij=ic/3; end
                    else begin ir=ic/w; ij=ic%w; end
                    pixel_in=sample(ir,ij,h,w,pattern);
                end else begin in_valid=0; pixel_in=0; end
            end
            // Random ready plus periodic long backpressure (12 clocks).
            out_ready=(rng[5:3] != 3'b000) && ((cycles%97) >= 12);
            @(posedge clk);
            cycles=cycles+1;
            if ((in_ready !== 1'b0) && (in_ready !== 1'b1)) fail("in_ready X/Z");
            if ((out_valid !== 1'b0) && (out_valid !== 1'b1)) fail("out_valid X/Z");
            if ((sram_wen_DN !== 1'b0) && (sram_wen_DN !== 1'b1)) fail("SRAM wen X/Z");
            if (dut.row_width !== (h-1) || dut.column_width !== (w-1)) fail("image dimensions mismatch");
            accepted=in_valid && in_ready;
            if (accepted) begin
                if (ic >= n) fail("too many input pixels");
                ic=ic+1;
            end
            if (!in_valid && in_ready && ic<n) src_gaps=src_gaps+1;

            if (dut.core_start) core_starts=core_starts+1;
            if (dut.in_reg_set) window_sets=window_sets+1;
            if (dut.in_en) begin
                if (dut.col_cen_cnt >= w-2) begin
                    pad_loads=pad_loads+1;
                    if (dut.in_en_buffer !== 1'b0 || sram_wen_DN !== 1'b1)
                        fail("right padding must not consume/write SRAM column");
                end else begin
                    real_loads=real_loads+1;
                    if (dut.in_en_buffer !== 1'b1 || sram_wen_DN !== 1'b0)
                        fail("real column missing SRAM write");
                end
            end
            if (!sram_wen_DN) begin
                if (wc>=n) fail("too many SRAM writes");
                wr=wc/w; wj=wc%w;
                ex_sram=expected_sram(wr,wj,h,w,pattern);
                if (sram_addr_DN !== wj || sram_wdata_DN !== ex_sram) begin
                    $display("SRAM write row=%0d col=%0d addr=%0d expected=%012h actual=%012h",wr,wj,sram_addr_DN,ex_sram,sram_wdata_DN);
                    fail("SRAM address/data mismatch");
                end
                wc=wc+1;
            end

            r=oc/w; c=oc%w;
            if (dut.l_w_start) begin
                if (pending || weight_starts!=oc) fail("duplicate/early weight start");
                if (dut.row_cen_cnt !== r || dut.col_cen_cnt !== c) fail("center coordinate mismatch");
                golden(r,c,h,w,pattern,ew,er,es,en,ed,eq);
                if (dut.window !== ew || dut.green_en !== ((r+c)%2==1)) begin
                    $display("WINDOW row=%0d col=%0d expected=%039h actual=%039h",r,c,ew,dut.window);
                    fail("window or Bayer selection mismatch");
                end
                pending=1; weight_starts=weight_starts+1;
            end
            if (dut.cal_start) begin
                if (!pending || cal_starts!=oc || weight_starts!=oc+1) fail("cal_start order/pulse mismatch");
                if (dut.Wr !== er || dut.Ws !== es || dut.window !== ew) begin
                    $display("WEIGHT row=%0d col=%0d Wr expected=%026h actual=%026h",r,c,er,dut.Wr);
                    $display("Ws expected=%026h actual=%026h",es,dut.Ws);
                    fail("weight or window mismatch at cal_start");
                end
                cal_starts=cal_starts+1;
            end
            if (dut.div_start) begin
                if (!pending || div_starts!=oc || cal_starts!=oc+1) fail("div_start order/pulse mismatch");
                if (dut.dividend !== en || dut.divisor !== ed) begin
                    $display("OPERANDS row=%0d col=%0d num expected=%0d actual=%0d den expected=%0d actual=%0d",r,c,en,dut.dividend,ed,dut.divisor);
                    fail("divider operand mismatch");
                end
                div_starts=div_starts+1;
            end
            if (held_out && (out_valid !== 1'b1 || pixel_out !== held_pixel))
                fail("out_valid or pixel_out changed under backpressure");
            if (out_valid) begin
                if (!pending || div_starts!=oc+1) fail("unexpected output");
                if (pixel_out !== eq) begin
                    $display("PIXEL row=%0d col=%0d expected=%0d actual=%0d",r,c,eq,pixel_out);
                    fail("pixel mismatch");
                end
                if (out_ready) begin
                    if ($test$plusargs("VERBOSE") && (oc<20 || oc>=n-5))
                        $display("PASS pixel (%0d,%0d) = %0d",r,c,pixel_out);
                    oc=oc+1; pending=0;
                    if (oc%w==0 && (oc/w)%64==0)
                        $display("  frame=%0d rows=%0d/%0d pixels=%0d",frame_id,oc/w,h,oc);
                end else stall_count=stall_count+1;
            end
            held_out=out_valid && !out_ready;
            held_pixel=pixel_out;
            if (ic+oc+wc == prev_progress) quiet=quiet+1;
            else begin quiet=0; prev_progress=ic+oc+wc; end
            if (quiet>1000 || cycles>120*n+10000) fail("watchdog timeout / deadlock");
            @(negedge clk);
        end
        in_valid=0; pixel_in=0; out_ready=1;
        if (ic!=n || wc!=n || weight_starts!=n || cal_starts!=n || div_starts!=n ||
            window_sets!=n || real_loads!=n || pad_loads!=2*h || core_starts!=h*(w-2)) begin
            $display("counts in=%0d out=%0d writes=%0d weights=%0d cal=%0d div=%0d sets=%0d real=%0d pad=%0d core=%0d",ic,oc,wc,weight_starts,cal_starts,div_starts,window_sets,real_loads,pad_loads,core_starts);
            fail("frame count mismatch");
        end
        if (stall_count==0 || src_gaps==0) fail("handshake stress was not exercised");
        // Confirm drained state and no extra transactions before next frame.
        repeat (8) begin
            @(posedge clk);
            if (out_valid !== 1'b0 || sram_wen_DN !== 1'b1 || dut.core_busy !== 1'b0 ||
                dut.core_start !== 1'b0 || dut.row_cen_cnt !== 11'd0 || dut.col_cen_cnt !== 11'd0)
                fail("unexpected activity after frame drain");
            @(negedge clk);
        end
        total_pixels=total_pixels+n;
        $display("PASS frame=%0d H=%0d W=%0d pixels=%0d writes=%0d pad=%0d stalls=%0d input_gaps=%0d cycles=%0d",frame_id,h,w,n,wc,pad_loads,stall_count,src_gaps,cycles);
    end
endtask

initial begin
    if ($test$plusargs("WAVE")) begin
        $dumpfile("DN_top.vcd");
        $dumpvars(0,dut);
        repeat (2000) @(posedge clk);
        $dumpoff;
    end
end

initial begin
    rst_n=0; in_valid=0; out_ready=0; pixel_in=0; img_size=0;
    frame_id=0; total_pixels=0; rng=32'h1ACEB00C;
    init_range_ref;
    repeat (4) @(negedge clk);
    rst_n=1;
    size_sel=0;
    if ($value$plusargs("SIZE=%d",size_sel)) begin
        if (size_sel<0 || size_sel>4) fail("SIZE must be 0..4");
    end
    if ($test$plusargs("ALL_SIZES")) begin
        for (s=0;s<5;s=s+1) run_frame(s,1);
    end else begin
        run_frame(size_sel,0);
        if (!$test$plusargs("ONE_FRAME")) run_frame(size_sel,1);
    end
    $display("ALL TESTS PASS: frames=%0d pixels=%0d",frame_id,total_pixels);
    $finish;
end
endmodule
