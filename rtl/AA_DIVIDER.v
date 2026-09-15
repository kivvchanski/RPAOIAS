`timescale 1ns / 1ps
//----------------------------------------------------------------------------
// AA_DIVIDER - делитель частоты.
// Формирует сигнал разрешения синхронизации CE частотой 1 кГц из тактового
// синхросигнала 100 МГц (коэффициент деления 100 000). Сигнал используется
// фильтрами дребезга контактов кнопок.
//----------------------------------------------------------------------------
module AA_DIVIDER(
    input          CLK,
    input          RST,
    output reg     CE
    );

`ifdef SIM_FAST
    localparam [16:0] DIV_VALUE = 17'd4;      // ускоренное моделирование
`else
    localparam [16:0] DIV_VALUE = 17'd100000; // 100 МГц / 100 000 = 1 кГц
`endif

    reg [16:0] DIV_CT;

    always @(posedge CLK)
        if (RST) begin
            DIV_CT <= 17'd0;
            CE     <= 1'b0;
        end else if (DIV_CT == DIV_VALUE - 17'd1) begin
            DIV_CT <= 17'd0;
            CE     <= 1'b1;
        end else begin
            DIV_CT <= DIV_CT + 17'd1;
            CE     <= 1'b0;
        end

endmodule
