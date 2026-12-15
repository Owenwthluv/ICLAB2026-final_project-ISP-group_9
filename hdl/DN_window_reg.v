//==================================================
// DN_window_reg.v - Verilog-2001
// Based on DN_window_reg.pdf (pages 1-3).
// Five 60-bit column registers hold one 5x5 window.
// MSB = top pixel; in_column0 = leftmost column.
// Synchronous active-low reset.
//
// Controller contract:
// in_reg_set: one pulse BEFORE loading each window.
// in_en: one pulse per accepted real or virtual column.
// For right padding, controller asserts this module's
// in_en, but NOT DN_buffer.in_en.
// Edge/margin flags stay stable during each window.
// load_done is high ON the last load, before its edge.
//
// Check flag encoding against the actual controller.
// COL_BASE2_SIDE is assumed to be 0 (left); the note's
// side index is ambiguous and p.2 uses side[1] for top.
//==================================================
module DN_window_reg (
    input         clk,
    input         rst_n,
    input         in_reg_set,
    input         in_en,
    input  [11:0] linebuffer0,
    input  [11:0] linebuffer1,
    input  [11:0] linebuffer2,
    input  [11:0] linebuffer3,
    input  [11:0] linebuffer4,
    input  [3:0]  edge_side,
    input  [3:0]  margin_side,

    output reg [59:0] in_column0,
    output reg [59:0] in_column1,
    output reg [59:0] in_column2,
    output reg [59:0] in_column3,
    output reg [59:0] in_column4,
    output            load_done
);


//----------------------------------
// Signal declaration
//----------------------------------
reg [1:0] column_cnt;
reg [59:0] in_column4_in;
wire col_base2_en;
wire row_base2_en, row_base1_en;
wire last2_col_en;
wire clear_en;


//----------------------------------
// Edge and margin detection (p.1-p.2)
// Other than the configurable left-side index,
// retain the flag equations shown in the notes.
//----------------------------------
assign col_base2_en = edge_side[1];
assign row_base2_en = edge_side[0];
assign row_base1_en = margin_side[0];
assign last2_col_en = margin_side[2] | edge_side[2];


//----------------------------------
// Load and clear control (p.1-p.3)
// in_en is the controller's S_LOAD / accepted-load
// enable for this module, not necessarily DN_buffer's.
//----------------------------------
assign clear_en = in_reg_set & col_base2_en;

//----------------------------------
// Column counter (p.1)
// First window: start at 0; load at count 0,1,2.
// Later windows: 3 -> 2 on start; load once.
//----------------------------------
always @(posedge clk) begin
    if (!rst_n)
        column_cnt <= 2'd0;
    else begin
        case ({in_en, in_reg_set})
        2'b01: begin
            if (col_base2_en)
                column_cnt <= 2'b0;
            else
                column_cnt <= column_cnt - 1'b1;
        end
        2'b10: column_cnt <= column_cnt + 1'b1;
        default: column_cnt <= column_cnt;
        endcase
    end
end

assign load_done = in_en & (column_cnt == 2'd2);

//----------------------------------
// Incoming column MUX (p.2)
// DN_buffer packs the first two rows at the MSB.
// Move valid pixels down for vertical top padding.
// Virtual right column has priority over row padding.
//----------------------------------
always @(*) begin
    if (last2_col_en)
        in_column4_in = 60'd0;
    else begin
        case ({row_base2_en, row_base1_en})
        2'b01: in_column4_in = {12'd0, linebuffer0, linebuffer1, linebuffer2, linebuffer3};
        2'b10: in_column4_in = {24'd0, linebuffer0, linebuffer1, linebuffer2};
        default: in_column4_in = {linebuffer0, linebuffer1, linebuffer2, linebuffer3, linebuffer4};
        endcase
    end
end

//----------------------------------
// Window column registers (p.2)
// Clear ALL five at the first window of each row.
// Clearing column4 too prevents stale left-padding data.
//----------------------------------
always @(posedge clk) begin
    if (!rst_n) begin
        in_column0 <= 60'd0;
        in_column1 <= 60'd0;
        in_column2 <= 60'd0;
        in_column3 <= 60'd0;
        in_column4 <= 60'd0;
    end
    else if (clear_en) begin
        in_column0 <= 60'd0;
        in_column1 <= 60'd0;
        in_column2 <= 60'd0;
        in_column3 <= 60'd0;
        in_column4 <= 60'd0;
    end
    else if (in_en) begin
        in_column0 <= in_column1;
        in_column1 <= in_column2;
        in_column2 <= in_column3;
        in_column3 <= in_column4;
        in_column4 <= in_column4_in;
    end
    else begin
        in_column0 <= in_column0;
        in_column1 <= in_column1;
        in_column2 <= in_column2;
        in_column3 <= in_column3;
        in_column4 <= in_column4;
    end
end

endmodule
