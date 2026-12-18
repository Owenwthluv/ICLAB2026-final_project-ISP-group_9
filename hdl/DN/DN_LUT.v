module DN_LUT (
    input  [11:0] distance,
    output reg [7:0] Ws_LUT
);

//----------------------------------
// Gaussian range weight, sigma_r = 200, step 8, zero tail cut
//----------------------------------
always @(*) begin
    case (distance[11:3])
        9'd0: Ws_LUT = 8'd255;
        9'd1: Ws_LUT = 8'd255;
        9'd2: Ws_LUT = 8'd254;
        9'd3: Ws_LUT = 8'd253;
        9'd4: Ws_LUT = 8'd251;
        9'd5: Ws_LUT = 8'd249;
        9'd6: Ws_LUT = 8'd247;
        9'd7: Ws_LUT = 8'd244;
        9'd8: Ws_LUT = 8'd241;
        9'd9: Ws_LUT = 8'd237;
        9'd10: Ws_LUT = 8'd233;
        9'd11: Ws_LUT = 8'd229;
        9'd12: Ws_LUT = 8'd225;
        9'd13: Ws_LUT = 8'd220;
        9'd14: Ws_LUT = 8'd216;
        9'd15: Ws_LUT = 8'd210;
        9'd16: Ws_LUT = 8'd205;
        9'd17: Ws_LUT = 8'd200;
        9'd18: Ws_LUT = 8'd194;
        9'd19: Ws_LUT = 8'd188;
        9'd20: Ws_LUT = 8'd182;
        9'd21: Ws_LUT = 8'd176;
        9'd22: Ws_LUT = 8'd170;
        9'd23: Ws_LUT = 8'd164;
        9'd24: Ws_LUT = 8'd158;
        9'd25: Ws_LUT = 8'd152;
        9'd26: Ws_LUT = 8'd145;
        9'd27: Ws_LUT = 8'd139;
        9'd28: Ws_LUT = 8'd133;
        9'd29: Ws_LUT = 8'd127;
        9'd30: Ws_LUT = 8'd121;
        9'd31: Ws_LUT = 8'd115;
        9'd32: Ws_LUT = 8'd110;
        9'd33: Ws_LUT = 8'd104;
        9'd34: Ws_LUT = 8'd98;
        9'd35: Ws_LUT = 8'd93;
        9'd36: Ws_LUT = 8'd88;
        9'd37: Ws_LUT = 8'd83;
        9'd38: Ws_LUT = 8'd78;
        9'd39: Ws_LUT = 8'd73;
        9'd40: Ws_LUT = 8'd69;
        9'd41: Ws_LUT = 8'd64;
        9'd42: Ws_LUT = 8'd60;
        9'd43: Ws_LUT = 8'd56;
        9'd44: Ws_LUT = 8'd52;
        9'd45: Ws_LUT = 8'd49;
        9'd46: Ws_LUT = 8'd45;
        9'd47: Ws_LUT = 8'd42;
        9'd48: Ws_LUT = 8'd39;
        9'd49: Ws_LUT = 8'd36;
        9'd50: Ws_LUT = 8'd33;
        9'd51: Ws_LUT = 8'd31;
        9'd52: Ws_LUT = 8'd28;
        9'd53: Ws_LUT = 8'd26;
        9'd54: Ws_LUT = 8'd24;
        9'd55: Ws_LUT = 8'd22;
        9'd56: Ws_LUT = 8'd20;
        9'd57: Ws_LUT = 8'd18;
        9'd58: Ws_LUT = 8'd17;
        9'd59: Ws_LUT = 8'd15;
        9'd60: Ws_LUT = 8'd14;
        9'd61: Ws_LUT = 8'd12;
        9'd62: Ws_LUT = 8'd11;
        9'd63: Ws_LUT = 8'd10;
        9'd64: Ws_LUT = 8'd9;
        9'd65: Ws_LUT = 8'd8;
        9'd66: Ws_LUT = 8'd7;
        9'd67: Ws_LUT = 8'd7;
        9'd68: Ws_LUT = 8'd6;
        9'd69: Ws_LUT = 8'd5;
        9'd70: Ws_LUT = 8'd5;
        9'd71: Ws_LUT = 8'd4;
        9'd72: Ws_LUT = 8'd4;
        9'd73: Ws_LUT = 8'd3;
        9'd74: Ws_LUT = 8'd3;
        9'd75: Ws_LUT = 8'd3;
        9'd76: Ws_LUT = 8'd2;
        9'd77: Ws_LUT = 8'd2;
        9'd78: Ws_LUT = 8'd2;
        9'd79: Ws_LUT = 8'd2;
        9'd80: Ws_LUT = 8'd1;
        9'd81: Ws_LUT = 8'd1;
        9'd82: Ws_LUT = 8'd1;
        9'd83: Ws_LUT = 8'd1;
        9'd84: Ws_LUT = 8'd1;
        9'd85: Ws_LUT = 8'd1;
        9'd86: Ws_LUT = 8'd1;
        9'd87: Ws_LUT = 8'd1;
        default: Ws_LUT = 8'd0;
    endcase
end

endmodule
