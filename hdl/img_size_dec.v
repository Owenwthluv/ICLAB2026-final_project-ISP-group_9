//==============================================================================
// img_size_dec.v  --  3-bit image size code -> width / height in pixels
//------------------------------------------------------------------------------
// Group 9 ISP, EE4292 IC Lab Fall 2026
//
// Size table from the interim user manual:
//
//   code | width | height
//   -----+-------+-------
//    0   |  256  |  256
//    1   |  512  |  512
//    2   |  640  |  480
//    3   | 1280  |  720
//    4   | 1920  | 1080
//   5-7  | reserved: decoded as 256x256
//==============================================================================
module img_size_dec (
    input      [2:0]  img_code,
    output reg [10:0] width,
    output reg [10:0] height
);

always @(*) begin
    case (img_code)
        3'd0:    begin width = 11'd256;  height = 11'd256;  end
        3'd1:    begin width = 11'd512;  height = 11'd512;  end
        3'd2:    begin width = 11'd640;  height = 11'd480;  end
        3'd3:    begin width = 11'd1280; height = 11'd720;  end
        3'd4:    begin width = 11'd1920; height = 11'd1080; end
        default: begin width = 11'd256;  height = 11'd256;  end
    endcase
end

endmodule
