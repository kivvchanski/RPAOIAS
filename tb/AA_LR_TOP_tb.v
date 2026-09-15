`timescale 1ns / 1ps
//----------------------------------------------------------------------------
// Тестбенч модуля верхнего уровня иерархии проекта.
// Проверяется весь тракт целиком: линия UART -> контроллер UART -> схема
// генерации ошибок -> конечный автомат -> ПЗУ и дешифраторы -> линия UART.
//
// По умолчанию тестбенч компилируется с ключом -DSIM_FAST (ускоренные
// делители частоты). Прогон на реальной скорости 600 бод выполняется целью
// "make top-real" и занимает несколько минут модельного времени.
//----------------------------------------------------------------------------
module AA_LR_TOP_tb;

`ifdef SIM_FAST
    localparam real BIT_T = 10.0 * 4.0 * 16.0;        // DIV_VALUE = 4, RATIO = 16
    localparam integer BTN_WAIT = 2000;               // время срабатывания фильтра
`else
    localparam real BIT_T = 1000000000.0 / 600.0;     // 600 бод
    localparam integer BTN_WAIT = 40000000;           // 16 мс фильтрации + запас
`endif

    reg  CLK      = 1'b0;
    reg  SYS_NRST = 1'b0;
    reg  BTN_0    = 1'b0;
    reg  BTN_1    = 1'b0;
    reg  UART_RXD = 1'b1;
    wire UART_TXD;

    integer errors = 0;
    integer rcnt   = 0;
    reg [7:0] resp [0:255];

    AA_LR_TOP DUT (
        .CLK      (CLK),
        .SYS_NRST (SYS_NRST),
        .BTN_0    (BTN_0),
        .BTN_1    (BTN_1),
        .UART_RXD (UART_RXD),
        .UART_TXD (UART_TXD)
        );

    always #5 CLK = ~CLK;                     // 100 МГц

    // При моделировании путь к MEM-файлу задаётся относительно корня
    // репозитория. В проекте Vivado файл добавляется в состав источников,
    // поэтому в самом модуле ПЗУ указано короткое имя "AA_ROM.mem".
    defparam DUT.ROM.MEM_FILE = "mem/AA_ROM.mem";

    // Передача кадра в линию UART_RXD (чётность Space, 1 стоповый бит)
    task send_frame(input [7:0] data);
        integer b;
        begin
            UART_RXD = 1'b0;    #(BIT_T);
            for (b = 0; b < 8; b = b + 1) begin
                UART_RXD = data[b]; #(BIT_T);
            end
            UART_RXD = 1'b0;    #(BIT_T);     // бит чётности Space
            UART_RXD = 1'b1;    #(BIT_T);     // стоповый бит
            #(BIT_T / 2.0);
        end
    endtask

    task send_line(input [8*8-1:0] s, input integer len);
        integer k;
        begin
            for (k = len - 1; k >= 0; k = k - 1)
                send_frame(s[8*k +: 8]);
            send_frame(8'h0D);
            send_frame(8'h0A);
        end
    endtask

    // Непрерывный приём кадров с линии UART_TXD
    initial begin : receiver
        integer b;
        reg [7:0] byte_r;
        forever begin
            @(negedge UART_TXD);
            #(BIT_T * 1.5);
            for (b = 0; b < 8; b = b + 1) begin
                byte_r[b] = UART_TXD;
                #(BIT_T);
            end
            resp[rcnt] = byte_r;
            rcnt = rcnt + 1;
        end
    end

    task expect_resp(input [8*48-1:0] s, input integer len, input [255:0] name);
        integer k;
        integer guard;
        begin
            guard = 0;
            while (rcnt < len && guard < 200000) begin
                #(BIT_T);
                guard = guard + 1;
            end
            #(BIT_T * 3);
            if (rcnt !== len) begin
                $display("ОШИБКА [%0s]: принято %0d кадров, ожидалось %0d", name, rcnt, len);
                errors = errors + 1;
            end else
                for (k = 0; k < len; k = k + 1)
                    if (resp[k] !== s[8*(len-1-k) +: 8]) begin
                        $display("ОШИБКА [%0s]: кадр %0d = %02Xh, ожидался %02Xh",
                                 name, k, resp[k], s[8*(len-1-k) +: 8]);
                        errors = errors + 1;
                    end
            $write("   ответ платы: \"");
            for (k = 0; k < rcnt; k = k + 1)
                if (resp[k] == 8'h0D)      $write("\\r");
                else if (resp[k] == 8'h0A) $write("\\n");
                else                       $write("%c", resp[k]);
            $write("\"\n");
            rcnt = 0;
        end
    endtask

    initial begin
        $dumpfile("sim/AA_LR_TOP_tb.vcd");
        $dumpvars(0, AA_LR_TOP_tb);

        repeat (10) @(posedge CLK);
        SYS_NRST = 1'b1;                       // снятие системного сброса
        #(BTN_WAIT);

        // --- 1. корректная посылка: 0 - 000001 = FFFF...FF -------------------
        $display("=== Случай 1: посылка \"000001\" + CR + LF ===");
        send_line("000001", 6);
        expect_resp("rEsult- FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF\015\n", 42, "RESULT");

        // --- 2. генерация ошибки чётности кнопкой BTN_1 ----------------------
        $display("=== Случай 2: нажата кнопка BTN_1 - ошибка чётности ===");
        BTN_1 = 1'b1;
        #(BTN_WAIT);
        send_frame(8'h31);                     // '1'
        expect_resp("ErRor: pAriTY uArT\015\n", 20, "PARITY");
        BTN_1 = 1'b0;
        #(BTN_WAIT);

        // --- 3. генерация ошибки формата кадра кнопкой BTN_0 -----------------
        $display("=== Случай 3: нажата кнопка BTN_0 - ошибка формата кадра ===");
        BTN_0 = 1'b1;
        #(BTN_WAIT);
        send_frame(8'h32);                     // '2'
        expect_resp("ErroR: FoRMat daTA UArt\015\n", 25, "FRAME");
        BTN_0 = 1'b0;
        #(BTN_WAIT);

        // --- 4. обе кнопки нажаты --------------------------------------------
        $display("=== Случай 4: нажаты обе кнопки - ошибка кадра и чётности ===");
        BTN_0 = 1'b1;
        BTN_1 = 1'b1;
        #(BTN_WAIT);
        send_frame(8'h33);                     // '3'
        expect_resp("ERRoR- UArT\015\n", 13, "BOTH");
        BTN_0 = 1'b0;
        BTN_1 = 1'b0;
        #(BTN_WAIT);

        // --- 5. вторая корректная посылка: накопление результата --------------
        $display("=== Случай 5: посылка \"0000FF\" + CR + LF ===");
        send_line("0000FF", 6);
        expect_resp("rEsult- FFFFFFFFFFFFFFFFFFFFFFFFFFFFFF00\015\n", 42, "RESULT-2");

        if (errors == 0) $display("AA_LR_TOP: ТЕСТ ПРОЙДЕН");
        else             $display("AA_LR_TOP: ТЕСТ ПРОВАЛЕН, ошибок: %0d", errors);
        $finish;
    end

endmodule
