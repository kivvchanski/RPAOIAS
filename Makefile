# Сборка и прогон тестбенчей проекта в Icarus Verilog.
#   make            - прогон всех тестбенчей (ускоренное моделирование)
#   make top-real   - прогон верхнего уровня на реальной скорости 600 бод
#   make lint       - статический анализ RTL в Verilator
#   make rom        - перегенерация MEM-файла ПЗУ
#   make waves      - список полученных VCD-файлов
#   make clean      - очистка результатов моделирования

IVERILOG = iverilog -g2005
VVP      = vvp
SIM      = sim
RTL      = rtl/AA_LR_TOP.v rtl/AA_UART.v rtl/AA_FSM.v rtl/AA_ROM.v \
           rtl/AA_DC_ASCII_HEX.v rtl/AA_DC_HEX_ASCII.v \
           rtl/AA_DIVIDER.v rtl/AA_BTN_FLTR.v

.PHONY: all dc_ascii_hex dc_hex_ascii uart fsm top top-real lint rom waves clean

all: dc_ascii_hex dc_hex_ascii uart fsm top
	@echo "=== все тестбенчи выполнены ==="

$(SIM):
	@mkdir -p $(SIM)

dc_ascii_hex: | $(SIM)
	@$(IVERILOG) -o $(SIM)/dc_ascii_hex.vvp rtl/AA_DC_ASCII_HEX.v tb/AA_DC_ASCII_HEX_tb.v
	@$(VVP) $(SIM)/dc_ascii_hex.vvp | grep -a -E 'ТЕСТ|ОШИБКА'

dc_hex_ascii: | $(SIM)
	@$(IVERILOG) -o $(SIM)/dc_hex_ascii.vvp rtl/AA_DC_HEX_ASCII.v tb/AA_DC_HEX_ASCII_tb.v
	@$(VVP) $(SIM)/dc_hex_ascii.vvp | grep -a -E 'ТЕСТ|ОШИБКА'

uart: | $(SIM)
	@$(IVERILOG) -o $(SIM)/uart.vvp rtl/AA_UART.v tb/AA_UART_tb.v
	@$(VVP) $(SIM)/uart.vvp | grep -a -E 'OK|ТЕСТ|ОШИБКА'

fsm: | $(SIM)
	@$(IVERILOG) -o $(SIM)/fsm.vvp rtl/AA_FSM.v rtl/AA_ROM.v \
		rtl/AA_DC_ASCII_HEX.v rtl/AA_DC_HEX_ASCII.v tb/AA_FSM_tb.v
	@$(VVP) $(SIM)/fsm.vvp | grep -a -E 'ответ|ТЕСТ|ОШИБКА'

top: | $(SIM)
	@$(IVERILOG) -DSIM_FAST -o $(SIM)/top.vvp $(RTL) tb/AA_LR_TOP_tb.v
	@$(VVP) $(SIM)/top.vvp | grep -a -E 'ответ|ТЕСТ|ОШИБКА'

top-real: | $(SIM)
	@echo "Моделирование на скорости 600 бод, потребуется несколько минут..."
	@$(IVERILOG) -o $(SIM)/top_real.vvp $(RTL) tb/AA_LR_TOP_tb.v
	@$(VVP) $(SIM)/top_real.vvp | grep -a -E 'ответ|ТЕСТ|ОШИБКА'

lint:
	@verilator --lint-only -Wall -Wno-DECLFILENAME -Wno-PINCONNECTEMPTY \
		--top-module AA_LR_TOP $(RTL) && echo "Verilator: замечаний нет"

rom:
	@python3 tools/gen_rom.py

waves:
	@ls -1 $(SIM)/*.vcd 2>/dev/null || echo "VCD-файлы не найдены, выполните make"

clean:
	@rm -rf $(SIM)
	@echo "результаты моделирования удалены"
