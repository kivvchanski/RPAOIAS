`timescale 1ns / 1ps
//----------------------------------------------------------------------------
// AA_UART - контроллер UART.
//
// Параметры кадра согласно варианту 1:
//   скорость передачи      600 бод
//   контроль чётности      Space (бит чётности всегда равен "0")
//   стоповых битов         1
//   RATIO                  16 (частота сэмплирования выше скорости в 16 раз)
//   синхронизатор RXD      3 триггера
//
// Взаимодействие с конечным автоматом:
//   порт STP - выдача принятого слова (строб RX_DATA_EN);
//   порт DRP - приём слова на передачу по протоколу ODPS.
//----------------------------------------------------------------------------
module AA_UART(
    // Системные сигналы
    input             CLK,
    input             RST,
    // UART
    input             RXD,
    output reg        TXD,
    // Порт STP
    output reg        RX_DATA_EN,
    output reg [9:0]  RX_DATA_T,
    // Порт DRP
    input             TX_RDY_T,
    input      [7:0]  TX_DATA_R,
    output reg        TX_RDY_R
    );

    //------------------------------------------------------------------------
    // Значение делителя частоты:
    //   DIV_VALUE = FREQ / (BAUDRATE * RATIO) = 100 000 000 / (600 * 16) =
    //             = 10416,(6) -> 10417
    //   Реальная частота сэмплирования 9599,69 Гц (скорость 599,98 бод),
    //   отклонение 0,003 % - допустимо, т.к. кадр содержит не более 11 бит.
    //------------------------------------------------------------------------
`ifdef SIM_FAST
    // Ускоренное моделирование: значение делителя занижено, чтобы прогон
    // тестбенча занимал секунды. В синтез идёт значение из ветви `else.
    localparam [13:0] DIV_VALUE = 14'd4;
`else
    localparam [13:0] DIV_VALUE = 14'd10417;
`endif

    // Состояния конечного автомата приёмника (кадр с одним стоповым битом)
    localparam [2:0] RX_IDLE  = 3'd0,
                     RX_RSTRB = 3'd1,
                     RX_RDT   = 3'd2,
                     RX_RPARB = 3'd3,
                     RX_RSTB1 = 3'd4,
                     RX_WEND  = 3'd5;

    // Состояния конечного автомата передатчика
    localparam [2:0] TX_IDLE  = 3'd0,
                     TX_WCE   = 3'd1,
                     TX_TSTRB = 3'd2,
                     TX_TDT   = 3'd3,
                     TX_TPARB = 3'd4,
                     TX_TSTB1 = 3'd5;

    (* ASYNC_REG = "TRUE" *) reg  [2:0]  RXD_SYNC;      // синхронизатор входного сигнала RXD
    reg  [13:0] DIV_CT;        // счётчик делителя частоты
    reg         UART_CE;       // разрешение синхронизации (600 * 16 Гц)
    reg  [3:0]  RX_SAMP_CT;    // счётчик сэмплов приёмника
    reg  [3:0]  TX_SAMP_CT;    // счётчик сэмплов передатчика
    reg  [2:0]  RX_ST;         // состояние RX_FSM
    reg  [2:0]  TX_ST;         // состояние TX_FSM
    reg  [2:0]  RX_DATA_CT;    // счётчик принимаемых бит данных
    reg  [2:0]  TX_DATA_CT;    // счётчик передаваемых бит данных
    reg         RXCT_R;        // синхронный сброс счётчика сэмплов RX
    reg         TXCT_R;        // синхронный сброс счётчика сэмплов TX
    reg  [7:0]  TX_DATA;       // сдвиговый регистр передатчика
    reg         TX_PAR_BIT_RG; // вычисленный бит чётности передатчика

    wire        RXD_RG;
    wire        RX_CE;
    wire        TX_CE;
    wire        PAR_CHECK;
    wire        PAR_CALC;

    //------------------------------------------------------------------------
    // Синхронизатор входного сигнала RXD: 3 последовательных триггера.
    // Стартовый бит всегда начинается с нуля, поэтому при RST триггеры
    // устанавливаются в "1" - это исключает ложный приём кадра.
    //------------------------------------------------------------------------
    always @(posedge CLK)
        if (RST) RXD_SYNC <= 3'b111;
        else     RXD_SYNC <= {RXD_SYNC[1:0], RXD};

    assign RXD_RG = RXD_SYNC[2];

    //------------------------------------------------------------------------
    // Делитель частоты
    //------------------------------------------------------------------------
    always @(posedge CLK)
        if (RST) begin
            DIV_CT  <= 14'd0;
            UART_CE <= 1'b0;
        end else if (DIV_CT == DIV_VALUE - 14'd1) begin
            DIV_CT  <= 14'd0;
            UART_CE <= 1'b1;
        end else begin
            DIV_CT  <= DIV_CT + 14'd1;
            UART_CE <= 1'b0;
        end

    //------------------------------------------------------------------------
    // Счётчики сэмплов. При RATIO = 16 выборка принимаемых данных
    // производится в середине бита (сэмпл 7), а очередной передаваемый бит
    // выдаётся в конце битового интервала (сэмпл 15).
    //------------------------------------------------------------------------
    always @(posedge CLK)
        if (RST)             RX_SAMP_CT <= 4'h0;
        else if (RXCT_R)     RX_SAMP_CT <= 4'h0;
        else if (UART_CE)    RX_SAMP_CT <= RX_SAMP_CT + 4'h1;

    always @(posedge CLK)
        if (RST)             TX_SAMP_CT <= 4'h0;
        else if (TXCT_R)     TX_SAMP_CT <= 4'h0;
        else if (UART_CE)    TX_SAMP_CT <= TX_SAMP_CT + 4'h1;

    assign RX_CE = UART_CE & (RX_SAMP_CT == 4'h7);
    assign TX_CE = UART_CE & (TX_SAMP_CT == 4'hF);

    //------------------------------------------------------------------------
    // Контроль чётности "Space": принятый бит чётности должен быть равен "0",
    // передаваемый бит чётности всегда равен "0".
    //------------------------------------------------------------------------
    assign PAR_CHECK = RXD_RG ^ 1'b0;
    assign PAR_CALC  = 1'b0;

    //------------------------------------------------------------------------
    // Конечный автомат приёмника RX_FSM
    //------------------------------------------------------------------------
    always @(posedge CLK)
        if (RST) begin
            RX_ST      <= RX_IDLE;
            RX_DATA_EN <= 1'b0;
            RX_DATA_T  <= 10'h000;
            RX_DATA_CT <= 3'b000;
            RXCT_R     <= 1'b1;
        end else
            case (RX_ST)
                RX_IDLE: begin
                    RX_DATA_EN <= 1'b0;
                    if (~RXD_RG) begin              // обнаружен стартовый бит
                        RX_DATA_T[9] <= 1'b0;
                        RX_DATA_T[8] <= 1'b0;
                        RX_DATA_CT   <= 3'b000;
                        RXCT_R       <= 1'b0;
                        RX_ST        <= RX_RSTRB;
                    end
                end

                RX_RSTRB:                           // приём стартового бита
                    if (RX_CE) begin
                        if (RXD_RG) begin           // ложный старт - помеха
                            RXCT_R <= 1'b1;
                            RX_ST  <= RX_IDLE;
                        end else
                            RX_ST  <= RX_RDT;
                    end

                RX_RDT:                             // приём данных, младшим вперёд
                    if (RX_CE) begin
                        RX_DATA_T[7:0] <= {RXD_RG, RX_DATA_T[7:1]};
                        RX_DATA_CT     <= RX_DATA_CT + 3'b001;
                        if (RX_DATA_CT == 3'h7)
                            RX_ST <= RX_RPARB;
                    end

                RX_RPARB:                           // приём бита чётности
                    if (RX_CE) begin
                        RX_DATA_T[8] <= PAR_CHECK;
                        RX_ST        <= RX_RSTB1;
                    end

                RX_RSTB1:                           // приём стопового бита
                    if (RX_CE) begin
                        if (RXD_RG) begin           // стоповый бит корректен
                            RX_DATA_EN <= 1'b1;
                            RXCT_R     <= 1'b1;
                            RX_ST      <= RX_IDLE;
                        end else begin              // ошибка формата кадра
                            RX_DATA_T[9] <= 1'b1;
                            RX_ST        <= RX_WEND;
                        end
                    end

                RX_WEND:                            // ожидание конца кадра
                    if (RXD_RG) begin
                        RX_DATA_EN <= 1'b1;
                        RXCT_R     <= 1'b1;
                        RX_ST      <= RX_IDLE;
                    end

                default: RX_ST <= RX_IDLE;
            endcase

    //------------------------------------------------------------------------
    // Конечный автомат передатчика TX_FSM
    //------------------------------------------------------------------------
    always @(posedge CLK)
        if (RST) begin
            TX_ST         <= TX_IDLE;
            TX_DATA       <= 8'h00;
            TX_PAR_BIT_RG <= 1'b0;
            TX_RDY_R      <= 1'b1;
            TX_DATA_CT    <= 3'b000;
            TXD           <= 1'b1;
            TXCT_R        <= 1'b1;
        end else
            case (TX_ST)
                TX_IDLE:                            // ожидание данных по ODPS
                    if (TX_RDY_T) begin
                        TX_DATA       <= TX_DATA_R;
                        TX_PAR_BIT_RG <= PAR_CALC;
                        TX_RDY_R      <= 1'b0;
                        TX_DATA_CT    <= 3'b000;
                        if (UART_CE) begin          // фаза совпала - сразу старт
                            TXD    <= 1'b0;
                            TXCT_R <= 1'b0;
                            TX_ST  <= TX_TSTRB;
                        end else
                            TX_ST  <= TX_WCE;
                    end

                TX_WCE:                             // ожидание сигнала UART_CE
                    if (UART_CE) begin
                        TXD    <= 1'b0;             // выдача стартового бита
                        TXCT_R <= 1'b0;
                        TX_ST  <= TX_TSTRB;
                    end

                TX_TSTRB:                           // передача стартового бита
                    if (TX_CE) begin
                        TXD     <= TX_DATA[0];
                        TX_DATA <= {1'b0, TX_DATA[7:1]};
                        TX_ST   <= TX_TDT;
                    end

                TX_TDT: begin                       // передача данных
                    if (TX_CE) begin
                        TX_DATA_CT <= TX_DATA_CT + 3'b001;
                        if (TX_DATA_CT == 3'h7) begin
                            TXD   <= TX_PAR_BIT_RG;
                            TX_ST <= TX_TPARB;
                        end else begin
                            TXD     <= TX_DATA[0];
                            TX_DATA <= {1'b0, TX_DATA[7:1]};
                        end
                    end
                end

                TX_TPARB:                           // передача бита чётности
                    if (TX_CE) begin
                        TXD   <= 1'b1;
                        TX_ST <= TX_TSTB1;
                    end

                TX_TSTB1:                           // передача стопового бита
                    if (TX_CE) begin
                        TX_RDY_R <= 1'b1;
                        TXCT_R   <= 1'b1;
                        TX_ST    <= TX_IDLE;
                    end

                default: TX_ST <= TX_IDLE;
            endcase

endmodule
