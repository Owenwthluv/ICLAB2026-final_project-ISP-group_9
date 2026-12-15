module DN_info_gen (
    input  [2:0]  img_size,
    input  [10:0] row_cen_cnt,
    input  [10:0] col_cen_cnt,
    input  [59:0] in_column0,
    input  [59:0] in_column1,
    input  [59:0] in_column2,
    input  [59:0] in_column3,
    input  [59:0] in_column4,

    output        green_en,
    output [3:0]  edge_side,
    output [3:0]  margin_side,
    output [155:0] window,
    output reg [10:0] row_width,
    output reg [10:0] column_width
);

//----------------------------------
// Signal declaration
//----------------------------------
wire [155:0] window_r_b;
wire [155:0] window_g;

//----------------------------------
// Image size (p.1)
//----------------------------------
always @(*) begin
    case (img_size)
        3'd0: begin
            row_width    = 11'd255;
            column_width = 11'd255;
        end
        3'd1: begin
            row_width    = 11'd511;
            column_width = 11'd511;
        end
        3'd2: begin
            row_width    = 11'd479;
            column_width = 11'd639;
        end
        3'd3: begin
            row_width    = 11'd719;
            column_width = 11'd1279;
        end
        3'd4: begin
            row_width    = 11'd1079;
            column_width = 11'd1919;
        end
        default: begin
            row_width    = 11'd0;
            column_width = 11'd0;
        end
    endcase
end

//----------------------------------
// Bayer color detection (p.1)
//----------------------------------
assign green_en = row_cen_cnt[0] ^ col_cen_cnt[0];

//----------------------------------
// Edge detection (p.1)
//----------------------------------
assign edge_side[0] = (row_cen_cnt == 11'd0);
assign edge_side[1] = (col_cen_cnt == 11'd0);
assign edge_side[2] = (col_cen_cnt == column_width);
assign edge_side[3] = (row_cen_cnt == row_width);

//----------------------------------
// Margin detection
// One pixel inside each edge; independent flags.
//----------------------------------
assign margin_side[0] = (row_cen_cnt == 11'd1);
assign margin_side[1] = (col_cen_cnt == 11'd1);
assign margin_side[2] = (col_cen_cnt == (column_width - 11'd1));
assign margin_side[3] = (row_cen_cnt == (row_width - 11'd1));

//----------------------------------
// R/B window selection (p.2)
// Same-color pixels: even local rows and columns.
// LSB first: P00, P02, P04, P20, P22, P24,
//            P40, P42, P44. Center = window[59:48].
//----------------------------------
assign window_r_b = {
    48'd0,
    in_column4[11:0],  in_column2[11:0],  in_column0[11:0],
    in_column4[35:24], in_column2[35:24], in_column0[35:24],
    in_column4[59:48], in_column2[59:48], in_column0[59:48]
};

//----------------------------------
// Green window selection (p.2)
// Same-color pixels: (local row + local col) even.
// LSB first: P00, P02, P04, P11, P13, P20, P22,
//            P24, P31, P33, P40, P42, P44.
// Center = window[83:72].
//----------------------------------
assign window_g = {
    in_column4[11:0],  in_column2[11:0],  in_column0[11:0],
    in_column3[23:12], in_column1[23:12],
    in_column4[35:24], in_column2[35:24], in_column0[35:24],
    in_column3[47:36], in_column1[47:36],
    in_column4[59:48], in_column2[59:48], in_column0[59:48]
};

//----------------------------------
// Window MUX (p.2)
//----------------------------------
assign window = green_en ? window_g : window_r_b;

endmodule
