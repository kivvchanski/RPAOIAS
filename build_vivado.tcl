# Собрать проект AA_LR для Nexys A7-100T.
# Запуск из корня репозитория:
#   vivado -mode batch -source build_vivado.tcl

set script_dir [file dirname [file normalize [info script]]]
set project_dir [file join $script_dir build_vivado]
set project_name AA_LR
set part_name xc7a100tcsg324-1

file mkdir $project_dir
create_project $project_name $project_dir -part $part_name -force

# ROM использует относительное имя "AA_ROM.mem" в $readmemh.
# Кладём файл в рабочий каталог проекта, откуда запускаются run synthesis/implementation.
file copy -force \
    [file join $script_dir mem AA_ROM.mem] \
    [file join $project_dir AA_ROM.mem]

set rtl_files [glob -nocomplain [file join $script_dir rtl *.v]]
if {[llength $rtl_files] == 0} {
    error "RTL-файлы не найдены в [file join $script_dir rtl]"
}
add_files -norecurse $rtl_files
add_files -fileset constrs_1 -norecurse \
    [file join $script_dir constraints AA_LR_TOP.xdc]
add_files -norecurse [file join $project_dir AA_ROM.mem]

set_property top AA_LR_TOP [get_filesets sources_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

set run_status [get_property STATUS [get_runs impl_1]]
puts "Implementation status: $run_status"
if {![string match "*Complete!*" $run_status]} {
    error "Сборка не завершилась успешно. Проверьте журнал run impl_1 в $project_dir"
}

# Проверка журнала синтеза: убедиться, что AA_ROM.mem был загружен без ошибок.
set synth_log [file join $project_dir ${project_name}.runs synth_1 runme.log]
if {![file exists $synth_log]} {
    error "Не найден журнал синтеза: $synth_log"
}
set fp [open $synth_log r]
set synth_text [read $fp]
close $fp
if {[string match "*Synth 8-4445*" $synth_text] || [string match "*can't open memory file*" $synth_text]} {
    error "Ошибка загрузки AA_ROM.mem при синтезе (см. $synth_log)"
}

# Отчёты по ресурсам и таймингам для контроля и отчёта (п. 21).
open_run impl_1
set util_rpt [file join $project_dir utilization.rpt]
set timing_rpt [file join $project_dir timing_summary.rpt]
report_utilization -file $util_rpt
report_timing_summary -file $timing_rpt

set impl_bit [file join $project_dir ${project_name}.runs impl_1 AA_LR_TOP.bit]
set out_bit [file join $project_dir AA_LR_TOP.bit]
if {![file exists $impl_bit]} {
    error "Файл прошивки не найден после сборки: $impl_bit"
}
file copy -force $impl_bit $out_bit

puts "Bitstream (copy): $out_bit"
puts "Bitstream (impl): $impl_bit"
puts "Utilization report: $util_rpt"
puts "Timing summary: $timing_rpt"
