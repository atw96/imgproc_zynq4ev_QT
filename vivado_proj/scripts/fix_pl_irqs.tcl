# fix_pl_irqs.tcl -- patch existing BD: add xlconcat_irq for PL IRQ sources.
# pl_ps_irq0[0]=frame_done_irq, [1]=axi_iic_0, [2]=axi_iic_1, [3]=axi_uartlite_0
set proj_dir [file normalize [file join [file dirname [info script]] ..]]
set repo_root [file normalize [file join $proj_dir ..]]
set xpr      [file join $proj_dir imgproc_axu4evb_ov5640.xpr]

open_project $xpr
open_bd_design [get_files zynq_imgproc_bd.bd]

set ::osd_uart_lib_only 1
source [file join $repo_root files add_osd_uart_bd.tcl]
unset ::osd_uart_lib_only

connect_pl_irqs
validate_bd_design
save_bd_design
generate_target all [get_files zynq_imgproc_bd.bd]
puts "INFO: IRQ BD patch saved"
close_project
