# Load env.local.yaml / env.example.yaml. Missing keys keep defaults.
proc imgproc_repo_root {} {
    set here [file dirname [file normalize [info script]]]
    return [file dirname $here]
}

proc imgproc_load_env {} {
    set root [imgproc_repo_root]
    set path [file join $root env.local.yaml]
    if {![file exists $path]} {
        set path [file join $root env.example.yaml]
    }
    array set ::imgproc_env {
        vivado {C:/Xilinx/Vivado/2020.1}
        vitis  {C:/Xilinx/Vitis/2020.1}
        jobs   8
    }
    if {![file exists $path]} {
        return
    }
    set fh [open $path r]
    while {[gets $fh line] >= 0} {
        set line [string trim $line]
        if {$line eq "" || [string match "#*" $line]} {
            continue
        }
        if {[regexp {^([A-Za-z0-9_]+):\s*(.*)$} $line -> key val]} {
            set val [string trim $val]
            set ::imgproc_env($key) $val
        }
    }
    close $fh
}

proc imgproc_env {key {default ""}} {
    if {![info exists ::imgproc_env]} {
        imgproc_load_env
    }
    if {[info exists ::imgproc_env($key)]} {
        return $::imgproc_env($key)
    }
    return $default
}
