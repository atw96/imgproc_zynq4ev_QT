set proj_dir [file normalize [file join [file dirname [info script]] ..]]
set repo_root [file normalize [file join $proj_dir ..]]
set xpr [file join $proj_dir imgproc_axu4evb_ov5640.xpr]
open_project $xpr
open_run impl_1
set xsa [file join $repo_root vitis_project imgproc_top_ov5640.xsa]
write_hw_platform -fixed -include_bit -force $xsa
puts "INFO: XSA -> $xsa size=[file size $xsa]"
close_project
