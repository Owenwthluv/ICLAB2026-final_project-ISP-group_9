//==============================================================================
// img_size_dec.v  --  3-bit image size code -> width / height in pixels
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
//
// Provisional size mapping agreed by the team (2026-12-07).
// Change only this file if the list changes.
//
//   code | width | height
//   -----+-------+-------
//    0   |   64  |   64
//    1   |  128  |  128
//    2   |  256  |  256
//    3   |  512  |  512
//    4   |  640  |  480
//    5   | 1280  |  720
//    6   | 1920  | 1080
//    7   | reserved: decoded as 64 (same as code 0) so the ISP never
//        | runs with an undefined size; the testbench should not use it.
//
// Constraints from the RTL: width and height >= 5, even (RGGB phase),
// width <= 1920 (line-buffer depth).
//==============================================================================
module img_size_dec (
    input      [2:0]  w_code,
    input      [2:0]  h_code,
    output reg [10:0] width,
    output reg [10:0] height
);

always @(*) begin
    case (w_code)
        3'd0:    width = 11'd64;
        3'd1:    width = 11'd128;
        3'd2:    width = 11'd256;
        3'd3:    width = 11'd512;
        3'd4:    width = 11'd640;
        3'd5:    width = 11'd1280;
        3'd6:    width = 11'd1920;
        default: width = 11'd64;     // 7: reserved
    endcase
    case (h_code)
        3'd0:    height = 11'd64;
        3'd1:    height = 11'd128;
        3'd2:    height = 11'd256;
        3'd3:    height = 11'd512;
        3'd4:    height = 11'd480;
        3'd5:    height = 11'd720;
        3'd6:    height = 11'd1080;
        default: height = 11'd64;    // 7: reserved
    endcase
end

endmodule
