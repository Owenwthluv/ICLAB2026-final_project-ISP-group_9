module GAMMA_LUT (
    input wire [5:0] index,
    output reg [11:0] y0,
    output reg [9:0] delta_y
);
    // Standard sRGB, UQ8.4, 64 segments.
    always @(*) begin
        case (index)
            6'd0: begin y0 = 12'd0; delta_y = 10'd537; end
            6'd1: begin y0 = 12'd537; delta_y = 10'd254; end
            6'd2: begin y0 = 12'd791; delta_y = 10'd187; end
            6'd3: begin y0 = 12'd978; delta_y = 10'd154; end
            6'd4: begin y0 = 12'd1132; delta_y = 10'd132; end
            6'd5: begin y0 = 12'd1264; delta_y = 10'd117; end
            6'd6: begin y0 = 12'd1381; delta_y = 10'd107; end
            6'd7: begin y0 = 12'd1488; delta_y = 10'd98; end
            6'd8: begin y0 = 12'd1586; delta_y = 10'd91; end
            6'd9: begin y0 = 12'd1677; delta_y = 10'd85; end
            6'd10: begin y0 = 12'd1762; delta_y = 10'd80; end
            6'd11: begin y0 = 12'd1842; delta_y = 10'd77; end
            6'd12: begin y0 = 12'd1919; delta_y = 10'd72; end
            6'd13: begin y0 = 12'd1991; delta_y = 10'd70; end
            6'd14: begin y0 = 12'd2061; delta_y = 10'd67; end
            6'd15: begin y0 = 12'd2128; delta_y = 10'd64; end
            6'd16: begin y0 = 12'd2192; delta_y = 10'd61; end
            6'd17: begin y0 = 12'd2253; delta_y = 10'd60; end
            6'd18: begin y0 = 12'd2313; delta_y = 10'd58; end
            6'd19: begin y0 = 12'd2371; delta_y = 10'd56; end
            6'd20: begin y0 = 12'd2427; delta_y = 10'd54; end
            6'd21: begin y0 = 12'd2481; delta_y = 10'd53; end
            6'd22: begin y0 = 12'd2534; delta_y = 10'd52; end
            6'd23: begin y0 = 12'd2586; delta_y = 10'd50; end
            6'd24: begin y0 = 12'd2636; delta_y = 10'd49; end
            6'd25: begin y0 = 12'd2685; delta_y = 10'd48; end
            6'd26: begin y0 = 12'd2733; delta_y = 10'd47; end
            6'd27: begin y0 = 12'd2780; delta_y = 10'd46; end
            6'd28: begin y0 = 12'd2826; delta_y = 10'd45; end
            6'd29: begin y0 = 12'd2871; delta_y = 10'd44; end
            6'd30: begin y0 = 12'd2915; delta_y = 10'd43; end
            6'd31: begin y0 = 12'd2958; delta_y = 10'd43; end
            6'd32: begin y0 = 12'd3001; delta_y = 10'd41; end
            6'd33: begin y0 = 12'd3042; delta_y = 10'd41; end
            6'd34: begin y0 = 12'd3083; delta_y = 10'd40; end
            6'd35: begin y0 = 12'd3123; delta_y = 10'd40; end
            6'd36: begin y0 = 12'd3163; delta_y = 10'd39; end
            6'd37: begin y0 = 12'd3202; delta_y = 10'd38; end
            6'd38: begin y0 = 12'd3240; delta_y = 10'd38; end
            6'd39: begin y0 = 12'd3278; delta_y = 10'd37; end
            6'd40: begin y0 = 12'd3315; delta_y = 10'd36; end
            6'd41: begin y0 = 12'd3351; delta_y = 10'd36; end
            6'd42: begin y0 = 12'd3387; delta_y = 10'd36; end
            6'd43: begin y0 = 12'd3423; delta_y = 10'd35; end
            6'd44: begin y0 = 12'd3458; delta_y = 10'd35; end
            6'd45: begin y0 = 12'd3493; delta_y = 10'd34; end
            6'd46: begin y0 = 12'd3527; delta_y = 10'd34; end
            6'd47: begin y0 = 12'd3561; delta_y = 10'd33; end
            6'd48: begin y0 = 12'd3594; delta_y = 10'd33; end
            6'd49: begin y0 = 12'd3627; delta_y = 10'd33; end
            6'd50: begin y0 = 12'd3660; delta_y = 10'd32; end
            6'd51: begin y0 = 12'd3692; delta_y = 10'd32; end
            6'd52: begin y0 = 12'd3724; delta_y = 10'd31; end
            6'd53: begin y0 = 12'd3755; delta_y = 10'd31; end
            6'd54: begin y0 = 12'd3786; delta_y = 10'd31; end
            6'd55: begin y0 = 12'd3817; delta_y = 10'd30; end
            6'd56: begin y0 = 12'd3847; delta_y = 10'd31; end
            6'd57: begin y0 = 12'd3878; delta_y = 10'd29; end
            6'd58: begin y0 = 12'd3907; delta_y = 10'd30; end
            6'd59: begin y0 = 12'd3937; delta_y = 10'd29; end
            6'd60: begin y0 = 12'd3966; delta_y = 10'd29; end
            6'd61: begin y0 = 12'd3995; delta_y = 10'd29; end
            6'd62: begin y0 = 12'd4024; delta_y = 10'd28; end
            6'd63: begin y0 = 12'd4052; delta_y = 10'd28; end
            default: begin y0 = 12'd0; delta_y = 10'd0; end
        endcase
    end
endmodule
