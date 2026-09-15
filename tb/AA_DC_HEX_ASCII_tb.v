`timescale 1ns / 1ps
//----------------------------------------------------------------------------
// Тестбенч дешифратора из HEX в ASCII (п. 14 задания).
// Проверяется преобразование всех шестнадцатеричных чисел в символы ASCII.
//----------------------------------------------------------------------------
module AA_DC_HEX_ASCII_tb;

    reg  [3:0] HEX;
    wire [7:0] ASCII;

    integer errors = 0;
    integer i;

    reg [7:0] expected;

    AA_DC_HEX_ASCII DUT (.HEX(HEX), .ASCII(ASCII));

    initial begin
        $dumpfile("sim/AA_DC_HEX_ASCII_tb.vcd");
        $dumpvars(0, AA_DC_HEX_ASCII_tb);

        $display("=== AA_DC_HEX_ASCII: перебор всех 16 значений ===");
        for (i = 0; i < 16; i = i + 1) begin
            HEX = i[3:0];
            #10;
            expected = (i < 10) ? (8'h30 + i[7:0]) : (8'h41 + i[7:0] - 8'd10);
            if (ASCII !== expected) begin
                $display("ОШИБКА: HEX=%Xh -> ASCII=%02Xh, ожидалось %02Xh ('%c')",
                         HEX, ASCII, expected, expected);
                errors = errors + 1;
            end else begin
                $display("HEX=%Xh -> ASCII=%02Xh ('%c')", HEX, ASCII, ASCII);
            end
        end

        if (errors == 0) $display("AA_DC_HEX_ASCII: ТЕСТ ПРОЙДЕН");
        else             $display("AA_DC_HEX_ASCII: ТЕСТ ПРОВАЛЕН, ошибок: %0d", errors);
        $finish;
    end

endmodule
