module demosaic #(
    parameter MAX_W = 1920,
    parameter DW    = 12        // pixel width
)(
    // global signal
    input               clk,
    input               s_rst_n,

    // frame control
    input      [10:0]   img_w,         // image width  in pixels (held)
    input      [10:0]   img_h,         // image height in pixels (held)

    // input port (Bayer)
    input               in_valid,
    input      [DW-1:0] pixel,

    // output port       
    output reg          in_ready,
    output reg          out_valid,
    output reg [DW-1:0] R_pixel,
    output reg [DW-1:0] G_pixel,
    output reg [DW-1:0] B_pixel
);
integer i;
localparam 2'd0 = IDLE, 2'd1 = LOAD, 2'd2 = DEMOSAIC;

// state register && state control signal
reg [1:0] state, nxt_state;
wire start     = in_valid && (state == IDLE);
wire data_ready = ({row_cnt[1:0],col_cnt[1:0]} == 4'b1010);
wire flush = row_cnt >= img_h; 
wire finished = (cen_col == img_w) && (cen_row == img_h);
wire adv = (!finished && (in_valid | flush)) && (state != IDLE);
wire cen_enable = adv && ()

// counter signal
reg [10:0] col_cnt,row_cnt;
reg [10:0] cen_col,cen_row;




// input wiring 
wire [DW*5 - 1 : 0] buffer_data;
wire [DW*5 - 1 : 0] data_org =  {buffer_data[DW*4 - 1 : 0], pixel}

// 5x5 window

reg [DW*5 - 1 : 0] window [0:4];


// state flow

always @(*) begin
    case(state)
    IDLE:       nxt_state = start      ? LOAD : IDLE;
    LOAD:       nxt_state = data_ready ? DEMOSAIC : LOAD;
    DEMOSAIC:   nxt_state = finished   ? IDLE : DEMOSAIC;
    endcase
end

always @(posedge clk ) begin
    if(s_rst_n!)begin
        load_cnt <= 0;
    end
    else begin
        if(state == LOAD)begin
            load_cnt = load_cnt + 1;
        end
    end
end

// line buffer

line_buffer my_buffer #(.DATA_W(DW), .DEPTH(MAX_W), .LINES(4), .ADDR_W($clog2(MAX_W)))(
    .clk(clk), .we(), .addr(), .wdata(data_org), .rdata(buffer_data)
);

// window loading

always @(posedge clk ) begin
    if(adv)begin
       for(i = 0; i < 4; i = i + 1 )begin
            window[i] <= window[i+1];
       end 
       window[4] <= data_org;
    end
end


endmodule