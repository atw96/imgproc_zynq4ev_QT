# Force OOC resynthesis of osd_blend after RTL change, then rebuild bit/XSA.
set proj_dir [file normalize [file join [file dirname [info script]] ..]]
set repo_root [file normalize [file join $proj_dir ..]]
set xpr [file join $proj_dir imgproc_axu4evb_ov5640.xpr]
set rpt_dir [file join $repo_root reports P4]
file mkdir $rpt_dir

open_project $xpr
set ooc [get_runs -quiet zynq_imgproc_bd_osd_blend_0_0_synth_1]
if {$ooc eq ""} {
    return -code error "ERROR: osd_blend OOC run missing"
}
puts "INFO: resetting OOC run $ooc"
reset_run $ooc
reset_run synth_1
launch_runs synth_1 -jobs 8
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    return -code error "ERROR: synth_1 failed"
}
if {[get_property PROGRESS $ooc] != "100%"} {
    return -code error "ERROR: osd_blend OOC synth failed"
}

reset_run impl_1
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    return -code error "ERROR: impl_1 failed"
}

set wns [get_property STATS.WNS [get_runs impl_1]]
set whs [get_property STATS.WHS [get_runs impl_1]]
puts "INFO: timing WNS=$wns WHS=$whs"
set tf [open [file join $rpt_dir timing_sofhold.txt] w]
puts $tf "WNS=$wns"
puts $tf "WHS=$whs"
close $tf
if {$wns < 0 || $whs < 0} {
    close_project
    return -code error "timing gate failed WNS=$wns WHS=$whs"
}

open_run impl_1
report_timing_summary -file [file join $rpt_dir timing_summary_sofhold.txt]
set bit_src [file join $proj_dir imgproc_axu4evb_ov5640.runs impl_1 imgproc_top_ov5640.bit]
puts "INFO: bitstream $bit_src size=[file size $bit_src]"
set xsa [file join $repo_root vitis_project imgproc_top_ov5640.xsa]
write_hw_platform -fixed -include_bit -force $xsa
puts "INFO: XSA -> $xsa size=[file size $xsa]"
close_project
