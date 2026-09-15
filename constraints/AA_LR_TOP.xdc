## Файл пользовательских ограничений для отладочной платы Digilent Nexys A7-100T
## ПЛИС Artix-7 XC7A100TCSG324-1.
## Составлен на основе Nexys-A7-100T-Master.xdc: раскомментированы и
## переименованы строки, соответствующие задействованным выводам проекта.

## Тактовый синхросигнал 100 МГц
set_property -dict { PACKAGE_PIN E3    IOSTANDARD LVCMOS33 } [get_ports { CLK }]; #IO_L12P_T1_MRCC_35 Sch=clk100mhz
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports { CLK }];

## Системный сброс - кнопка CPU RESET (активный уровень низкий)
set_property -dict { PACKAGE_PIN C12   IOSTANDARD LVCMOS33 } [get_ports { SYS_NRST }]; #IO_L3P_T0_DQS_AD1P_15 Sch=cpu_resetn

## Кнопки генерации искусственных ошибок
## BTN_0 - кнопка BTNL, генерация ошибки формата кадра
## BTN_1 - кнопка BTNR, генерация ошибки чётности данных
set_property -dict { PACKAGE_PIN P17   IOSTANDARD LVCMOS33 } [get_ports { BTN_0 }]; #IO_L12P_T1_MRCC_14 Sch=btnl
set_property -dict { PACKAGE_PIN M17   IOSTANDARD LVCMOS33 } [get_ports { BTN_1 }]; #IO_L10N_T1_D15_14 Sch=btnr

## Интерфейс USB-RS232.
## Внимание на направление сигналов: UART_TXD_IN - это линия, по которой
## передаёт компьютер, поэтому она подключается ко входу приёмника ПЛИС, а
## UART_RXD_OUT - линия, по которой передаёт ПЛИС.
set_property -dict { PACKAGE_PIN C4    IOSTANDARD LVCMOS33 } [get_ports { UART_RXD }]; #IO_L7P_T1_AD6P_35 Sch=uart_txd_in
set_property -dict { PACKAGE_PIN D4    IOSTANDARD LVCMOS33 } [get_ports { UART_TXD }]; #IO_L11N_T1_SRCC_35 Sch=uart_rxd_out

## Конфигурирование
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property CFGBVS VCCO [current_design]
