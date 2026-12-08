`timescale 1ns / 1ps
//----------------------------------------------------------------------------
// Тестбенч конечного автомата. Автомат моделируется вместе с ПЗУ и обоими
// дешифраторами; контроллер UART заменён поведенческой моделью порта DTP,
// что позволяет проверить логику обработки команд без задержек протокола.
//
// Проверяются: накопление операнда, операция вычитания с внутренним
// регистром, выдача сообщения результата и всех четырёх сообщений об ошибках.
//----------------------------------------------------------------------------
module AA_FSM_tb;

    reg         CLK = 1'b0;
    reg         RST = 1'b1;

    reg         RX_DATA_EN = 1'b0;
    reg  [9:0]  RX_DATA_R  = 10'h000;

    wire        TX_RDY_T;
    wire [7:0]  TX_DATA_T;
    reg         TX_RDY_R = 1'b1;

    wire [7:0]  ASCII_DATA;
    wire        HEX_FLG;
    wire [3:0]  DC_HEX_DATA;
    wire [3:0]  HEX_DATA;
    wire [7:0]  DC_ASCII_DATA;
    wire [6:0]  ADDR;
    wire [7:0]  DATA;

    integer errors = 0;
    integer i;
    integer rcnt = 0;
    reg [7:0] resp [0:255];
    reg [3:0] busy = 4'd0;

    AA_FSM DUT (
        .CLK(CLK), .RST(RST),
        .RX_DATA_EN(RX_DATA_EN), .RX_DATA_R(RX_DATA_R),
        .TX_RDY_T(TX_RDY_T), .TX_DATA_T(TX_DATA_T), .TX_RDY_R(TX_RDY_R),
        .ASCII_DATA(ASCII_DATA), .HEX_FLG(HEX_FLG), .DC_HEX_DATA(DC_HEX_DATA),
        .HEX_DATA(HEX_DATA), .DC_ASCII_DATA(DC_ASCII_DATA),
        .ADDR(ADDR), .DATA(DATA)
        );

    AA_DC_ASCII_HEX DC_AH (.ASCII(ASCII_DATA), .HEX(DC_HEX_DATA), .HEX_FLG(HEX_FLG));
    AA_DC_HEX_ASCII DC_HA (.HEX(HEX_DATA), .ASCII(DC_ASCII_DATA));
    AA_ROM #(.MEM_FILE("mem/AA_ROM.mem")) ROM (.ADDR(ADDR), .DATA(DATA));

    always #5 CLK = ~CLK;

    //------------------------------------------------------------------------
    // Поведенческая модель контроллера UART со стороны порта DTP:
    // после каждой передачи по ODPS приёмник занят несколько тактов.
    //------------------------------------------------------------------------
    always @(posedge CLK)
        if (RST) begin
            TX_RDY_R <= 1'b1;
            busy     <= 4'd0;
        end else if (TX_RDY_T && TX_RDY_R) begin
            TX_RDY_R <= 1'b0;
            busy     <= 4'd5;
        end else if (busy != 4'd0)
            busy <= busy - 4'd1;
        else
            TX_RDY_R <= 1'b1;

    // Сбор переданных автоматом байтов
    always @(posedge CLK)
        if (!RST && TX_RDY_T && TX_RDY_R) begin
            resp[rcnt] = TX_DATA_T;
            rcnt = rcnt + 1;
        end

    //------------------------------------------------------------------------
    // Выдача принятого контроллером UART слова на порт данных автомата
    //------------------------------------------------------------------------
    task send_word(input [1:0] err, input [7:0] data);
        begin
            // Стимул выдаётся неблокирующими присваиваниями: иначе комбинационные
            // дешифраторы не успевают установиться к тому же фронту, на котором
            // автомат защёлкивает RX_DATA_EN.
            @(posedge CLK);
            RX_DATA_R  <= {err, data};
            RX_DATA_EN <= 1'b1;
            @(posedge CLK);
            RX_DATA_EN <= 1'b0;
            repeat (3) @(posedge CLK);
        end
    endtask

    // Передача строки символов без ошибок
    task send_str(input [8*8-1:0] s, input integer len);
        integer k;
        begin
            for (k = len - 1; k >= 0; k = k - 1)
                send_word(2'b00, s[8*k +: 8]);
        end
    endtask

    // Ожидание конца выдачи ответа и его проверка.
    // CR в эталонных строках задан как \015 - escape-последовательности
    // \r в языке Verilog нет.
    task expect_resp(input [8*48-1:0] s, input integer len, input [255:0] name);
        integer k;
        begin
            while (TX_RDY_T !== 1'b1) @(posedge CLK);   // начало выдачи сообщения
            while (TX_RDY_T !== 1'b0) @(posedge CLK);   // конец выдачи сообщения
            repeat (2) @(posedge CLK);
            if (rcnt !== len) begin
                $display("ОШИБКА [%0s]: принято %0d байт, ожидалось %0d", name, rcnt, len);
                errors = errors + 1;
            end else begin
                for (k = 0; k < len; k = k + 1)
                    if (resp[k] !== s[8*(len-1-k) +: 8]) begin
                        $display("ОШИБКА [%0s]: байт %0d = %02Xh ('%c'), ожидался %02Xh ('%c')",
                                 name, k, resp[k], resp[k],
                                 s[8*(len-1-k) +: 8], s[8*(len-1-k) +: 8]);
                        errors = errors + 1;
                    end
            end
            $write("   ответ: \"");
            for (k = 0; k < rcnt; k = k + 1)
                if (resp[k] == 8'h0D)      $write("\\r");
                else if (resp[k] == 8'h0A) $write("\\n");
                else                       $write("%c", resp[k]);
            $write("\"\n");
            rcnt = 0;
        end
    endtask

    //------------------------------------------------------------------------
    initial begin
        $dumpfile("sim/AA_FSM_tb.vcd");
        $dumpvars(0, AA_FSM_tb);

        repeat (5) @(posedge CLK);
        RST = 1'b0;
        repeat (5) @(posedge CLK);

        // --- 1. первый операнд: 0 - 000001 = FFFF...FF ----------------------
        $display("=== Случай 1: операнд 000001, операция вычитания ===");
        send_str("000001", 6);
        send_word(2'b00, 8'h0D);
        send_word(2'b00, 8'h0A);
        expect_resp("rEsult- FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF\015\n", 42, "RESULT-1");

        // --- 2. второй операнд: FFFF...FF - 000002 = FFFF...FD --------------
        $display("=== Случай 2: операнд 000002, накопление в регистре ===");
        send_str("000002", 6);
        send_word(2'b00, 8'h0D);
        send_word(2'b00, 8'h0A);
        expect_resp("rEsult- FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFD\015\n", 42, "RESULT-2");

        // --- 3. символ, не соответствующий формату --------------------------
        $display("=== Случай 3: операнд содержит символ 'G' ===");
        send_word(2'b00, 8'h30);
        send_word(2'b00, 8'h47);            // 'G'
        expect_resp("ERROR:foRmaT dAta\015\n", 19, "FORMAT-ERR");

        // --- 4. неверный разделитель вместо CR ------------------------------
        $display("=== Случай 4: вместо символа CR принят 'X' ===");
        send_str("0000FF", 6);
        send_word(2'b00, 8'h58);            // 'X'
        expect_resp("ERROR:foRmaT dAta\015\n", 19, "SEPARATOR-ERR");

        // --- 5. ошибка чётности данных --------------------------------------
        $display("=== Случай 5: слово с ошибкой чётности (ERR = 01) ===");
        send_word(2'b01, 8'h31);
        expect_resp("ErRor: pAriTY uArT\015\n", 20, "PARITY-ERR");

        // --- 6. ошибка формата кадра ----------------------------------------
        $display("=== Случай 6: слово с ошибкой формата кадра (ERR = 10) ===");
        send_word(2'b10, 8'h32);
        expect_resp("ErroR: FoRMat daTA UArt\015\n", 25, "FRAME-ERR");

        // --- 7. ошибка формата кадра и чётности -----------------------------
        $display("=== Случай 7: слово с обеими ошибками (ERR = 11) ===");
        send_word(2'b11, 8'h33);
        expect_resp("ERRoR- UArT\015\n", 13, "BOTH-ERR");

        // --- 8. после ошибки автомат снова принимает операнд -----------------
        $display("=== Случай 8: работа после ошибки, операнд 000003 ===");
        send_str("000003", 6);
        send_word(2'b00, 8'h0D);
        send_word(2'b00, 8'h0A);
        expect_resp("rEsult- FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFA\015\n", 42, "RESULT-3");

        // --- 9. ошибка в середине операнда, затем корректный операнд ---------
        // Проверяет сброс счётчика символов DATA_CT в ветке ошибки состояния RDT.
        $display("=== Случай 9: ошибка на 3-м символе, затем операнд 000004 ===");
        send_word(2'b00, 8'h30);
        send_word(2'b00, 8'h31);
        send_word(2'b00, 8'h47);            // 'G' - ошибка в состоянии RDT
        expect_resp("ERROR:foRmaT dAta\015\n", 19, "MID-OPERAND-ERR");
        send_str("000004", 6);
        send_word(2'b00, 8'h0D);
        send_word(2'b00, 8'h0A);
        expect_resp("rEsult- FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF6\015\n", 42, "RESULT-4");

        if (errors == 0) $display("AA_FSM: ТЕСТ ПРОЙДЕН");
        else             $display("AA_FSM: ТЕСТ ПРОВАЛЕН, ошибок: %0d", errors);
        $finish;
    end

    initial begin
        #2000000;
        $display("AA_FSM: ТЕСТ ПРОВАЛЕН - превышено время моделирования");
        $finish;
    end

endmodule
