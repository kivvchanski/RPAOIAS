`timescale 1ns / 1ps
//----------------------------------------------------------------------------
// AA_BTN_FLTR - цифровой фильтр подавления дребезга контактов кнопки.
//
// Входной сигнал проходит через синхронизатор из двух триггеров. Пока
// синхронизированный вход и выходной триггер не совпадают, счётчик
// инкрементируется по сигналу CE; при достижении максимального значения
// принятый уровень записывается в выходной триггер. Любое совпадение
// сбрасывает счётчик в ноль, поэтому короткие импульсы дребезга подавляются.
//
// При CE частотой 1 кГц и CNTR_WIDTH = 4 время фильтрации равно 16 мс.
//----------------------------------------------------------------------------
module AA_BTN_FLTR #(
    parameter [3:0] CNTR_WIDTH = 4
    )(
    input      CLK,
    input      RST,
    input      CE,
    input      BTN_IN,
    output     BTN_OUT,
    output reg BTN_CEO
    );

    reg [CNTR_WIDTH-1:0] FLTR_CNT;
    reg                  BTN_D, BTN_S1, BTN_S2;

    // Синхронизатор входного сигнала
    always @(posedge CLK)
        if (RST) begin
            BTN_D  <= 1'b0;
            BTN_S1 <= 1'b0;
        end else begin
            BTN_D  <= BTN_IN;
            BTN_S1 <= BTN_D;
        end

    // Основной счётчик
    always @(posedge CLK)
        if (RST)
            FLTR_CNT <= {CNTR_WIDTH{1'b0}};
        else if (!(BTN_S1 ^ BTN_S2))            // уровни совпали - сброс в ноль
            FLTR_CNT <= {CNTR_WIDTH{1'b0}};
        else if (CE)
            FLTR_CNT <= FLTR_CNT + 1'b1;

    // Выходной триггер
    always @(posedge CLK)
        if (RST)
            BTN_S2 <= 1'b0;
        else if (&FLTR_CNT & CE)
            BTN_S2 <= BTN_S1;

    // Детектор фронта нажатия
    always @(posedge CLK)
        if (RST)
            BTN_CEO <= 1'b0;
        else
            BTN_CEO <= &FLTR_CNT & CE & BTN_S1;

    assign BTN_OUT = BTN_S2;

endmodule
