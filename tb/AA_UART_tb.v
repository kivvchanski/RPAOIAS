`timescale 1ns / 1ps
//----------------------------------------------------------------------------
// Тестбенч контроллера UART (п. 6 задания).
// Рассматриваемые случаи:
//   1. приём данных без ошибки;
//   2. приём данных с ошибкой формата кадра;
//   3. приём данных с ошибкой чётности;
//   4. приём данных с ошибкой формата кадра и чётности данных;
//   5. передача слова данных.
// Формат кадра: 600 бод, контроль чётности Space, 1 стоповый бит.
//----------------------------------------------------------------------------
module AA_UART_tb;

    localparam real BIT_T = 1000000000.0 / 600.0; // длительность бита, нс

    reg         CLK = 1'b0;
    reg         RST = 1'b1;
    reg         RXD = 1'b1;
    wire        TXD;
    wire        RX_DATA_EN;
    wire [9:0]  RX_DATA_T;
    reg         TX_RDY_T = 1'b0;
    reg  [7:0]  TX_DATA_R = 8'h00;
    wire        TX_RDY_R;

    integer errors = 0;
    integer i;

    reg [7:0] rx_byte;
    reg       rx_par;
    reg       rx_stop;
    reg       rx_start;

    AA_UART DUT (
        .CLK(CLK), .RST(RST),
        .RXD(RXD), .TXD(TXD),
        .RX_DATA_EN(RX_DATA_EN), .RX_DATA_T(RX_DATA_T),
        .TX_RDY_T(TX_RDY_T), .TX_DATA_R(TX_DATA_R), .TX_RDY_R(TX_RDY_R)
        );

    always #5 CLK = ~CLK;                 // 100 МГц

    //------------------------------------------------------------------------
    // Передача кадра на вход RXD приёмника
    //------------------------------------------------------------------------
    task send_frame(input [7:0] data, input par_bit, input stop_bit);
        integer b;
        begin
            RXD = 1'b0;             #(BIT_T);           // стартовый бит
            for (b = 0; b < 8; b = b + 1) begin
                RXD = data[b];      #(BIT_T);           // данные, младшим вперёд
            end
            RXD = par_bit;          #(BIT_T);           // бит чётности
            RXD = stop_bit;         #(BIT_T);           // стоповый бит
            RXD = 1'b1;             #(BIT_T);           // линия в состоянии покоя
        end
    endtask

    //------------------------------------------------------------------------
    // Проверка принятого слова на выходе порта STP
    //------------------------------------------------------------------------
    task check_rx(input [9:0] expected, input [255:0] name);
        begin
            @(posedge RX_DATA_EN);
            @(posedge CLK);
            if (RX_DATA_T !== expected) begin
                $display("ОШИБКА [%0s]: RX_DATA_T = %b (ERR=%b, DATA=%02Xh), ожидалось %b",
                         name, RX_DATA_T, RX_DATA_T[9:8], RX_DATA_T[7:0], expected);
                errors = errors + 1;
            end else
                $display("OK [%0s]: RX_DATA_T = %b (ERR=%b, DATA=%02Xh)",
                         name, RX_DATA_T, RX_DATA_T[9:8], RX_DATA_T[7:0]);
        end
    endtask

    //------------------------------------------------------------------------
    // Приём кадра с выхода TXD передатчика
    //------------------------------------------------------------------------
    task recv_frame;
        integer b;
        begin
            @(negedge TXD);                 // фронт стартового бита
            #(BIT_T / 2.0) rx_start = TXD;  // середина стартового бита
            for (b = 0; b < 8; b = b + 1) begin
                #(BIT_T) rx_byte[b] = TXD;
            end
            #(BIT_T) rx_par  = TXD;
            #(BIT_T) rx_stop = TXD;
        end
    endtask

    //------------------------------------------------------------------------
    initial begin
        $dumpfile("sim/AA_UART_tb.vcd");
        $dumpvars(0, AA_UART_tb);

        repeat (10) @(posedge CLK);
        RST = 1'b0;
        repeat (10) @(posedge CLK);

        // --- 1. приём данных без ошибки -------------------------------------
        $display("=== Случай 1: приём данных без ошибки ===");
        fork
            send_frame(8'h41, 1'b0, 1'b1);              // 'A', чётность 0, стоп 1
            check_rx(10'b00_0100_0001, "RX-OK");
        join

        // --- 2. ошибка формата кадра ----------------------------------------
        $display("=== Случай 2: приём данных с ошибкой формата кадра ===");
        fork
            send_frame(8'h55, 1'b0, 1'b0);              // стоповый бит равен "0"
            check_rx(10'b10_0101_0101, "RX-FRAME-ERR");
        join

        // --- 3. ошибка чётности ---------------------------------------------
        $display("=== Случай 3: приём данных с ошибкой чётности ===");
        fork
            send_frame(8'h3C, 1'b1, 1'b1);              // бит чётности равен "1"
            check_rx(10'b01_0011_1100, "RX-PARITY-ERR");
        join

        // --- 4. ошибка формата кадра и чётности ------------------------------
        $display("=== Случай 4: ошибка формата кадра и чётности данных ===");
        fork
            send_frame(8'hF0, 1'b1, 1'b0);
            check_rx(10'b11_1111_0000, "RX-BOTH-ERR");
        join

        // --- 5. передача слова данных ----------------------------------------
        $display("=== Случай 5: передача слова данных ===");
        if (TX_RDY_R !== 1'b1) begin
            $display("ОШИБКА: передатчик не готов к приёму данных по ODPS");
            errors = errors + 1;
        end
        fork
            begin
                @(posedge CLK);
                TX_DATA_R = 8'h5A;
                TX_RDY_T  = 1'b1;
                @(posedge CLK);
                while (TX_RDY_R !== 1'b1) @(posedge CLK);  // ожидание передачи ODPS
                @(posedge CLK);
                TX_RDY_T = 1'b0;
            end
            recv_frame;
        join
        if (rx_start !== 1'b0 || rx_byte !== 8'h5A || rx_par !== 1'b0 || rx_stop !== 1'b1) begin
            $display("ОШИБКА [передача]: старт=%b данные=%02Xh чётность=%b стоп=%b, ожидалось 0/5Ah/0/1",
                     rx_start, rx_byte, rx_par, rx_stop);
            errors = errors + 1;
        end else
            $display("OK [передача]: старт=%b данные=%02Xh чётность=%b стоп=%b",
                     rx_start, rx_byte, rx_par, rx_stop);

        #(BIT_T);
        if (errors == 0) $display("AA_UART: ТЕСТ ПРОЙДЕН");
        else             $display("AA_UART: ТЕСТ ПРОВАЛЕН, ошибок: %0d", errors);
        $finish;
    end

    // сторожевой таймер
    initial begin
        #200000000;
        $display("AA_UART: ТЕСТ ПРОВАЛЕН - превышено время моделирования");
        $finish;
    end

endmodule
