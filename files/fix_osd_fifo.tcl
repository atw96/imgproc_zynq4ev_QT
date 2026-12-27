set repo [file normalize [file join [file dirname [info script]] ..]]
open_project [file join $repo vivado_proj imgproc_axu4evb_ov5640.xpr]
open_bd_design [get_files zynq_imgproc_bd.bd]
set_property CONFIG.TUSER_WIDTH {1} [get_bd_cells axis_osd_fifo]
validate_bd_design
save_bd_design
generate_target all [get_files zynq_imgproc_bd.bd]
close_project
puts "INFO: OSD FIFO TUSER fixed"
