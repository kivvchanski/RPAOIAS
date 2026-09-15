`timescale 1ns / 1ps
//----------------------------------------------------------------------------
// Тестбенч дешифратора из ASCII в HEX (п. 11 задания).
// Проверяются: все 16 шестнадцатеричных символов в верхнем регистре,
// все буквы в нижнем регистре, а также символы, не соответствующие
// шестнадцатеричному числу (полный перебор остальных 256 - 22 кодов).
//----------------------------------------------------------------------------
module AA_DC_ASCII_HEX_tb;

    reg  [7:0] ASCII;
    wire [3:0] HEX;
    wire       HEX_FLG;

    integer errors = 0;
    integer i;

    reg [3:0] exp_hex;
    reg       exp_flg;

    AA_DC_ASCII_HEX DUT (.ASCII(ASCII), .HEX(HEX), .HEX_FLG(HEX_FLG));

    // эталонная модель дешифратора
    task ref_model(input [7:0] code);
        begin
            if (code >= 8'h30 && code <= 8'h39) begin
                exp_hex = code[3:0];        exp_flg = 1'b1;
            end else if (code >= 8'h41 && code <= 8'h46) begin
                exp_hex = code[3:0] + 4'h9; exp_flg = 1'b1;
            end else if (code >= 8'h61 && code <= 8'h66) begin
                exp_hex = code[3:0] + 4'h9; exp_flg = 1'b1;
            end else begin
                exp_hex = 4'h0;             exp_flg = 1'b0;
            end
        end
    endtask

    task check(input [7:0] code);
        begin
            ASCII = code;
            #10;
            ref_model(code);
            if (HEX_FLG !== exp_flg || (exp_flg && HEX !== exp_hex)) begin
                $display("ОШИБКА: ASCII=%02Xh ('%c') -> HEX=%Xh FLG=%b, ожидалось HEX=%Xh FLG=%b",
                         code, code, HEX, HEX_FLG, exp_hex, exp_flg);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("sim/AA_DC_ASCII_HEX_tb.vcd");
        $dumpvars(0, AA_DC_ASCII_HEX_tb);

        $display("=== AA_DC_ASCII_HEX: перебор всех 256 кодов ===");
        for (i = 0; i < 256; i = i + 1)
            check(i[7:0]);

        // контрольные точки для временной диаграммы в отчёте
        check(8'h30); // '0'
        check(8'h39); // '9'
        check(8'h41); // 'A'
        check(8'h46); // 'F'
        check(8'h61); // 'a'
        check(8'h66); // 'f'
        check(8'h47); // 'G' - не шестнадцатеричный символ
        check(8'h0D); // CR  - не шестнадцатеричный символ

        if (errors == 0) $display("AA_DC_ASCII_HEX: ТЕСТ ПРОЙДЕН");
        else             $display("AA_DC_ASCII_HEX: ТЕСТ ПРОВАЛЕН, ошибок: %0d", errors);
        $finish;
    end

endmodule
