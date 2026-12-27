# Vivado xsim batch for osd_blend
set repo [file normalize [file join [file dirname [info script]] ../..]]
set src  [file join $repo files sources_1 project src osd_blend.v]
set tb   [file join $repo sim osd tb_osd_blend.v]
set out  [file join $repo reports P1]
file mkdir $out
cd $out
if {[catch {exec xvlog $src $tb} msg]} {
    puts $msg
    exit 1
}
puts $msg
if {[catch {exec xelab tb_osd_blend -s tb_osd_blend -debug typical} msg]} {
    puts $msg
    exit 1
}
puts $msg
if {[catch {exec xsim tb_osd_blend -runall} msg]} {
    puts $msg
    exit 1
}
puts $msg
if {![string match "*TB_OSD_BLEND PASS*" $msg]} {
    puts "ERROR: OSD TB did not pass"
    exit 1
}
puts "INFO: OSD simulation PASS"
exit 0
