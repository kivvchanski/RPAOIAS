`timescale 1ns / 1ps
//----------------------------------------------------------------------------
// AA_FSM - конечный автомат системы обработки команд.
//
// Анализирует данные, принятые контроллером UART, накапливает операнд,
// выполняет операцию с внутренним регистром результата и выдаёт на передачу
// сообщение из ПЗУ (результат либо одну из ошибок).
//
// Параметры варианта 1:
//   тип операции                 вычитание
//   разрядность принимаемых данных   24 бита -> N = 3 байта, 2*N = 6 символов
//   разрядность результата          128 бит -> K = 32 шестнадцатеричные цифры
//   разрядность адреса ПЗУ            7 бит (MEM_WIDTH = 7)
//----------------------------------------------------------------------------
module AA_FSM(
    // Системные сигналы
    input             CLK,
    input             RST,
    // Порт данных
    input             RX_DATA_EN,
    input      [9:0]  RX_DATA_R,
    // Порт DTP
    output reg        TX_RDY_T,
    output reg [7:0]  TX_DATA_T,
    input             TX_RDY_R,
    // Сигналы дешифратора из ASCII в HEX
    output     [7:0]  ASCII_DATA,
    input             HEX_FLG,
    input      [3:0]  DC_HEX_DATA,
    // Сигналы дешифратора из HEX в ASCII
    output     [3:0]  HEX_DATA,
    input      [7:0]  DC_ASCII_DATA,
    // Сигналы памяти
    output reg [6:0]  ADDR,
    input      [7:0]  DATA
    );

    //------------------------------------------------------------------------
    // Адресная карта ПЗУ (см. mem/AA_ROM.mem, tools/gen_rom.py)
    //------------------------------------------------------------------------
    localparam [6:0] RES_A0 = 7'h00, RES_A1 = 7'h07; // «rEsult- »
    localparam [6:0] FMT_A0 = 7'h08, FMT_A1 = 7'h18; // «ERROR:foRmaT dAta»
    localparam [6:0] PAR_A0 = 7'h19, PAR_A1 = 7'h2A; // «ErRor: pAriTY uArT»
    localparam [6:0] FRM_A0 = 7'h2B, FRM_A1 = 7'h41; // «ErroR: FoRMat daTA UArt»
    localparam [6:0] BTH_A0 = 7'h42, BTH_A1 = 7'h4C; // «ERRoR- UArT»

    // Число символов операнда (2*N) и число цифр результата (K)
    localparam [2:0] DATA_LAST = 3'd5;  // 2*N - 1 = 5
    localparam [5:0] RES_LAST  = 6'd32; // K = 32

    // Состояния конечного автомата
    localparam [3:0] IDLE = 4'd0,
                     RDT  = 4'd1,
                     RCR  = 4'd2,
                     RLF  = 4'd3,
                     TRES = 4'd4,
                     TMEM = 4'd5,
                     TDT  = 4'd6,
                     TCR  = 4'd7,
                     TLF  = 4'd8;

    reg [3:0]   ST;          // состояние автомата
    reg [2:0]   DATA_CT;     // счётчик принимаемых символов операнда
    reg [5:0]   RES_CT;      // счётчик передаваемых цифр результата
    reg [127:0] RES_REG;     // внутренний регистр результата
    reg [23:0]  DATA_REG;    // сдвиговый регистр принимаемых данных
    reg [6:0]   END_ADDR;    // последний адрес выводимого сообщения
    reg         RES_FLG;     // признак вывода результата операции

    wire [6:0] ERR_A0_MX;
    wire [6:0] ERR_A1_MX;
    wire       DATA_ERR;
    wire [5:0] NIB_IDX;

    //------------------------------------------------------------------------
    // Комбинационные схемы сигналов конечного автомата
    //------------------------------------------------------------------------
    // Признак ошибки кадра или чётности в принятом слове
    assign DATA_ERR = RX_DATA_R[9] | RX_DATA_R[8];

    // Мультиплексоры адресов сообщения об ошибке, управляемые полем ERR
    assign ERR_A0_MX = (RX_DATA_R[9:8] == 2'b00) ? FMT_A0 :
                       (RX_DATA_R[9:8] == 2'b01) ? PAR_A0 :
                       (RX_DATA_R[9:8] == 2'b10) ? FRM_A0 : BTH_A0;

    assign ERR_A1_MX = (RX_DATA_R[9:8] == 2'b00) ? FMT_A1 :
                       (RX_DATA_R[9:8] == 2'b01) ? PAR_A1 :
                       (RX_DATA_R[9:8] == 2'b10) ? FRM_A1 : BTH_A1;

    // Принятый символ - на дешифратор из ASCII в HEX
    assign ASCII_DATA = RX_DATA_R[7:0];

    // Мультиплексор тетрад регистра результата: первой выдаётся старшая цифра
    assign NIB_IDX  = (RES_CT < RES_LAST) ? (RES_LAST - 6'd1 - RES_CT) : 6'd0;
    assign HEX_DATA = RES_REG[NIB_IDX*4 +: 4];

    //------------------------------------------------------------------------
    // Конечный автомат
    //------------------------------------------------------------------------
    always @(posedge CLK)
        if (RST) begin
            ST        <= IDLE;
            TX_DATA_T <= 8'h00;
            TX_RDY_T  <= 1'b0;
            DATA_CT   <= 3'b000;
            RES_CT    <= 6'd0;
            RES_REG   <= 128'd0;
            DATA_REG  <= 24'd0;
            ADDR      <= 7'h00;
            END_ADDR  <= 7'h00;
            RES_FLG   <= 1'b0;
        end else
            case (ST)
                //------------------------------------------------------------
                IDLE:                               // ожидание данных
                    if (RX_DATA_EN) begin
                        if (DATA_ERR | ~HEX_FLG) begin
                            ADDR     <= ERR_A0_MX;
                            END_ADDR <= ERR_A1_MX;
                            DATA_CT  <= 3'b000;
                            ST       <= TRES;
                        end else begin
                            ADDR     <= RES_A0;
                            END_ADDR <= RES_A1;
                            DATA_REG <= {DATA_REG[19:0], DC_HEX_DATA};
                            DATA_CT  <= DATA_CT + 3'b001;
                            ST       <= RDT;
                        end
                    end

                //------------------------------------------------------------
                RDT:                                // приём символов операнда
                    if (RX_DATA_EN) begin
                        if (DATA_ERR | ~HEX_FLG) begin
                            ADDR     <= ERR_A0_MX;
                            END_ADDR <= ERR_A1_MX;
                            DATA_CT  <= 3'b000;     // сброс счётчика символов операнда
                            ST       <= TRES;
                        end else begin
                            DATA_REG <= {DATA_REG[19:0], DC_HEX_DATA};
                            if (DATA_CT == DATA_LAST) begin
                                DATA_CT <= 3'b000;
                                ST      <= RCR;
                            end else
                                DATA_CT <= DATA_CT + 3'b001;
                        end
                    end

                //------------------------------------------------------------
                RCR:                                // приём символа CR
                    if (RX_DATA_EN) begin
                        if (DATA_ERR | (RX_DATA_R[7:0] != 8'h0D)) begin
                            ADDR     <= ERR_A0_MX;
                            END_ADDR <= ERR_A1_MX;
                            ST       <= TRES;
                        end else
                            ST <= RLF;
                    end

                //------------------------------------------------------------
                RLF:                                // приём символа LF
                    if (RX_DATA_EN) begin
                        if (DATA_ERR | (RX_DATA_R[7:0] != 8'h0A)) begin
                            ADDR     <= ERR_A0_MX;
                            END_ADDR <= ERR_A1_MX;
                        end else begin
                            RES_REG <= RES_REG - {104'd0, DATA_REG}; // вычитание
                            RES_FLG <= 1'b1;
                        end
                        ST <= TRES;
                    end

                //------------------------------------------------------------
                TRES: begin                         // начало выдачи сообщения
                    TX_DATA_T <= DATA;
                    TX_RDY_T  <= 1'b1;
                    ADDR      <= ADDR + 7'h01;
                    ST        <= TMEM;
                end

                //------------------------------------------------------------
                TMEM:                               // передача данных из ПЗУ
                    if (TX_RDY_R) begin
                        if (ADDR == END_ADDR + 7'h01) begin
                            if (RES_FLG) begin      // далее - цифры результата
                                RES_FLG   <= 1'b0;
                                TX_DATA_T <= DC_ASCII_DATA;
                                RES_CT    <= RES_CT + 6'd1;
                                ST        <= TDT;
                            end else begin          // сообщение об ошибке
                                TX_DATA_T <= 8'h0D;
                                ST        <= TCR;
                            end
                        end else begin
                            TX_DATA_T <= DATA;
                            ADDR      <= ADDR + 7'h01;
                        end
                    end

                //------------------------------------------------------------
                TDT:                                // передача цифр результата
                    if (TX_RDY_R) begin
                        if (RES_CT == RES_LAST) begin
                            TX_DATA_T <= 8'h0D;
                            RES_CT    <= 6'd0;
                            ST        <= TCR;
                        end else begin
                            TX_DATA_T <= DC_ASCII_DATA;
                            RES_CT    <= RES_CT + 6'd1;
                        end
                    end

                //------------------------------------------------------------
                TCR:                                // передача символа CR
                    if (TX_RDY_R) begin
                        TX_DATA_T <= 8'h0A;
                        ST        <= TLF;
                    end

                //------------------------------------------------------------
                TLF:                                // передача символа LF
                    if (TX_RDY_R) begin
                        TX_RDY_T <= 1'b0;
                        ST       <= IDLE;
                    end

                //------------------------------------------------------------
                default: ST <= IDLE;
            endcase

endmodule
