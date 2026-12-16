# Загрузка файла прошивки AA_LR_TOP.bit на плату Digilent Nexys A7-100T (xc7a100t).
# Использование:
#   vivado -mode batch -source program_fpga.tcl
#   vivado -mode batch -source program_fpga.tcl -tclargs path/to/AA_LR_TOP.bit

set script_dir [file dirname [file normalize [info script]]]
set default_copy [file join $script_dir build_vivado AA_LR_TOP.bit]
set default_impl [file join $script_dir build_vivado AA_LR.runs impl_1 AA_LR_TOP.bit]

if {[llength $argv] > 0 && [string trim [lindex $argv 0]] ne ""} {
    set bit_file [file normalize [lindex $argv 0]]
} elseif {[file exists $default_copy]} {
    set bit_file $default_copy
} else {
    set bit_file $default_impl
}

if {![file exists $bit_file]} {
    error "Файл прошивки (.bit) не найден: $bit_file\nСначала запустите build_vivado.bat для генерации AA_LR_TOP.bit."
}

puts "Bitstream: $bit_file"

open_hw_manager
connect_hw_server -allow_non_jtag

if {[catch {open_hw_target} err]} {
    catch {disconnect_hw_server}
    catch {close_hw_manager}
    error "Не удалось подключиться к плате Nexys A7-100T по JTAG: $err\nПроверьте кабель micro-USB (PROG/UART), питание платы, перемычку JP1 (JTAG) и драйверы Digilent."
}

set devices [get_hw_devices xc7a100t*]
if {[llength $devices] == 0} {
    catch {close_hw_target}
    catch {disconnect_hw_server}
    catch {close_hw_manager}
    error "Микросхема xc7a100t* не найдена в цепочке JTAG."
}

set dev [lindex $devices 0]
current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev
set_property PROGRAM.FILE $bit_file $dev
program_hw_devices $dev

puts "ПЛИС $dev успешно прошита файлом: $bit_file"

catch {close_hw_target}
catch {disconnect_hw_server}
catch {close_hw_manager}
