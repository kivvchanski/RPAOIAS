`timescale 1ns / 1ps
//----------------------------------------------------------------------------
// AA_DC_ASCII_HEX - дешифратор из ASCII в HEX.
// Преобразует ASCII-символ шестнадцатеричной цифры в её значение.
// HEX_FLG = 1, если принятый символ соответствует цифре 0-9, A-F или a-f.
//----------------------------------------------------------------------------
module AA_DC_ASCII_HEX(
    input      [7:0] ASCII,
    output reg [3:0] HEX,
    output reg       HEX_FLG
    );

    always @(*)
        case (ASCII)
            8'h30         : begin HEX = 4'h0; HEX_FLG = 1'b1; end // '0'
            8'h31         : begin HEX = 4'h1; HEX_FLG = 1'b1; end // '1'
            8'h32         : begin HEX = 4'h2; HEX_FLG = 1'b1; end // '2'
            8'h33         : begin HEX = 4'h3; HEX_FLG = 1'b1; end // '3'
            8'h34         : begin HEX = 4'h4; HEX_FLG = 1'b1; end // '4'
            8'h35         : begin HEX = 4'h5; HEX_FLG = 1'b1; end // '5'
            8'h36         : begin HEX = 4'h6; HEX_FLG = 1'b1; end // '6'
            8'h37         : begin HEX = 4'h7; HEX_FLG = 1'b1; end // '7'
            8'h38         : begin HEX = 4'h8; HEX_FLG = 1'b1; end // '8'
            8'h39         : begin HEX = 4'h9; HEX_FLG = 1'b1; end // '9'
            8'h41, 8'h61  : begin HEX = 4'hA; HEX_FLG = 1'b1; end // 'A', 'a'
            8'h42, 8'h62  : begin HEX = 4'hB; HEX_FLG = 1'b1; end // 'B', 'b'
            8'h43, 8'h63  : begin HEX = 4'hC; HEX_FLG = 1'b1; end // 'C', 'c'
            8'h44, 8'h64  : begin HEX = 4'hD; HEX_FLG = 1'b1; end // 'D', 'd'
            8'h45, 8'h65  : begin HEX = 4'hE; HEX_FLG = 1'b1; end // 'E', 'e'
            8'h46, 8'h66  : begin HEX = 4'hF; HEX_FLG = 1'b1; end // 'F', 'f'
            default       : begin HEX = 4'h0; HEX_FLG = 1'b0; end // не HEX-цифра
        endcase

endmodule
