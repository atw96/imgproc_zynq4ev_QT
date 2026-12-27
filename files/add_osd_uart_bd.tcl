################################################################
# add_osd_uart_bd.tcl
# Incremental OSD blend + OSD VDMA + AXI UARTLite on zynq_imgproc_bd.
# Source from create_bd_ov5640.tcl with ::osd_uart_lib_only set,
# or source inside an open project.
#
# Addresses (PS HPM0):
#   axi_vdma_osd   0xA0070000 (64K)
#   axi_uartlite_0 0xA0080000 (4K)
#   osd_blend_0    0xA0090000 (4K)
################################################################

# Wire all PL interrupt sources into pl_ps_irq0 through an xlconcat.
# Bit 0 = frame_done_irq (kept first so existing numbering stays stable),
# bit 1 = axi_iic_0 (OV5640 I2C), bit 2 = axi_iic_1 (ADV7511 I2C),
# bit 3 = axi_uartlite_0 (J8 UI UART).
# The zynq_ultra_ps_e IP hook widens pl_ps_irq0 to 4 bits automatically.
proc connect_pl_irqs {} {
    puts "INFO: wiring PL interrupts via xlconcat_irq -> pl_ps_irq0"
    set ps [get_bd_cells zynq_ultra_ps_e_0]
    set irq_pin [get_bd_pins zynq_ultra_ps_e_0/pl_ps_irq0]
    set concat [get_bd_cells -quiet xlconcat_irq]
    if {[llength $concat] == 0} {
        set concat [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat:2.1 xlconcat_irq]
    }
    set_property CONFIG.NUM_PORTS {4} $concat
    set sources [list \
        frame_done_irq \
        axi_iic_0/iic2intc_irpt \
        axi_iic_1/iic2intc_irpt \
        axi_uartlite_0/interrupt \
    ]
    for {set i 0} {$i < [llength $sources]} {incr i} {
        set src [lindex $sources $i]
        set sp [get_bd_ports -quiet $src]
        if {![llength $sp]} {
            set sp [get_bd_pins -quiet $src]
        }
        if {![llength $sp]} {
            error "IRQ source not found: $src"
        }
        set dst [get_bd_pins xlconcat_irq/In$i]
        set dst_net  [get_bd_nets -quiet -of_objects $dst]
        set src_net  [get_bd_nets -quiet -of_objects $sp]
        if {[llength $dst_net]} {
            if {$dst_net ne $src_net} {
                delete_bd_objs $dst_net
            }
        }
        if {![llength [get_bd_nets -quiet -of_objects $dst]]} {
            connect_bd_net $sp $dst
        }
        puts "INFO: IRQ In$i <- $src"
    }
    set dout [get_bd_pins xlconcat_irq/dout]
    set dout_net [get_bd_nets -quiet -of_objects $dout]
    set irq_net  [get_bd_nets -quiet -of_objects $irq_pin]
    if {$dout_net ne "" && $dout_net eq $irq_net} {
        puts "INFO: xlconcat_irq already drives pl_ps_irq0"
    } else {
        if {$irq_net ne ""} {
            delete_bd_objs $irq_net
        }
        if {$dout_net ne ""} {
            delete_bd_objs $dout_net
        }
        connect_bd_net $dout $irq_pin
    }
    puts "INFO: pl_ps_irq0 width = [get_property CONFIG.PSU__NUM_F2P0__INTR__INPUTS $ps] (LEFT=[get_property LEFT $irq_pin])"
}

proc add_osd_uart_cells {} {
    if {[llength [get_bd_cells -quiet osd_blend_0]]} {
        puts "INFO: OSD/UART path already present"
        connect_pl_irqs
        return
    }
    puts "INFO: adding OSD VDMA / UARTLite / osd_blend / HP3"

    set_property CONFIG.NUM_MI {10} [get_bd_cells axi_sc_cfg]

    # HP3 / SAXIGP5 dedicated to OSD VDMA
    set_property -dict [list \
        CONFIG.PSU__USE__S_AXI_GP5 {1} \
        CONFIG.PSU__SAXIGP5__DATA_WIDTH {32} \
    ] [get_bd_cells zynq_ultra_ps_e_0]

    set vdma [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_vdma:6.3 axi_vdma_osd]
    set_property -dict [list \
        CONFIG.c_include_mm2s            {1} \
        CONFIG.c_include_s2mm            {0} \
        CONFIG.c_include_sg              {0} \
        CONFIG.c_num_fstores             {1} \
        CONFIG.c_addr_width              {32} \
        CONFIG.c_include_mm2s_dre        {0} \
        CONFIG.c_m_axi_mm2s_data_width   {32} \
        CONFIG.c_m_axis_mm2s_tdata_width {32} \
        CONFIG.c_mm2s_linebuffer_depth   {2048} \
        CONFIG.c_mm2s_max_burst_length   {16} \
        CONFIG.c_mm2s_genlock_mode       {0} \
        CONFIG.c_use_mm2s_fsync          {0} \
    ] $vdma

    set fifo [create_bd_cell -type ip -vlnv xilinx.com:ip:axis_data_fifo:2.0 axis_osd_fifo]
    set_property -dict [list \
        CONFIG.TDATA_NUM_BYTES {4} \
        CONFIG.FIFO_DEPTH      {2048} \
        CONFIG.HAS_TLAST       {1} \
        CONFIG.TUSER_WIDTH     {1} \
    ] $fifo

    set uart [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_uartlite:2.0 axi_uartlite_0]
    set_property -dict [list \
        CONFIG.C_BAUDRATE        {115200} \
        CONFIG.C_DATA_BITS       {8} \
        CONFIG.C_USE_PARITY      {0} \
        CONFIG.C_S_AXI_ACLK_FREQ_HZ {150000000} \
    ] $uart

    set blend [create_bd_cell -type module -reference osd_blend osd_blend_0]

    set sc_hp3 [create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 axi_sc_hp3]
    set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1}] $sc_hp3

    create_bd_port -dir O ui_uart_txd
    create_bd_port -dir I ui_uart_rxd

    # Insert blend between subset converter and vid_out
    set vid_in [get_bd_intf_pins v_axi4s_vid_out_0/video_in]
    set old_net [get_bd_intf_nets -of_objects $vid_in]
    if {$old_net ne ""} {
        delete_bd_objs $old_net
    }
    connect_bd_intf_net [get_bd_intf_pins axis_subset_converter_0/M_AXIS] \
        [get_bd_intf_pins osd_blend_0/S_AXIS_VID]
    connect_bd_intf_net [get_bd_intf_pins osd_blend_0/M_AXIS_VID] \
        [get_bd_intf_pins v_axi4s_vid_out_0/video_in]
    connect_bd_intf_net [get_bd_intf_pins axi_vdma_osd/M_AXIS_MM2S] \
        [get_bd_intf_pins axis_osd_fifo/S_AXIS]
    connect_bd_intf_net [get_bd_intf_pins axis_osd_fifo/M_AXIS] \
        [get_bd_intf_pins osd_blend_0/S_AXIS_OSD]
    connect_bd_intf_net [get_bd_intf_pins axi_vdma_osd/M_AXI_MM2S] \
        [get_bd_intf_pins axi_sc_hp3/S00_AXI]
    connect_bd_intf_net [get_bd_intf_pins axi_sc_hp3/M00_AXI] \
        [get_bd_intf_pins zynq_ultra_ps_e_0/S_AXI_HP3_FPD]

    connect_bd_intf_net [get_bd_intf_pins axi_sc_cfg/M07_AXI] \
        [get_bd_intf_pins axi_vdma_osd/S_AXI_LITE]
    connect_bd_intf_net [get_bd_intf_pins axi_sc_cfg/M08_AXI] \
        [get_bd_intf_pins axi_uartlite_0/S_AXI]
    connect_bd_intf_net [get_bd_intf_pins axi_sc_cfg/M09_AXI] \
        [get_bd_intf_pins osd_blend_0/S_AXI]

    connect_bd_net [get_bd_pins axi_uartlite_0/tx] [get_bd_ports ui_uart_txd]
    connect_bd_net [get_bd_pins axi_uartlite_0/rx] [get_bd_ports ui_uart_rxd]

    set plclk [get_bd_pins zynq_ultra_ps_e_0/pl_clk0]
    set rst   [get_bd_pins rst_ps8_0_150m/peripheral_aresetn]
    foreach pin {
        axi_vdma_osd/s_axi_lite_aclk
        axi_vdma_osd/m_axi_mm2s_aclk
        axi_vdma_osd/m_axis_mm2s_aclk
        axis_osd_fifo/s_axis_aclk
        axi_uartlite_0/s_axi_aclk
        osd_blend_0/s_axi_aclk
        axi_sc_hp3/aclk
        zynq_ultra_ps_e_0/saxihp3_fpd_aclk
    } {
        connect_bd_net $plclk [get_bd_pins $pin]
    }
    foreach pin {
        axi_vdma_osd/axi_resetn
        axis_osd_fifo/s_axis_aresetn
        axi_uartlite_0/s_axi_aresetn
        osd_blend_0/s_axi_aresetn
        axi_sc_hp3/aresetn
    } {
        connect_bd_net $rst [get_bd_pins $pin]
    }

    if {[llength [get_bd_pins -quiet axi_vdma_osd/mm2s_fsync]]} {
        if {![llength [get_bd_cells -quiet xlconst_osd_zero]]} {
            set zero [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 xlconst_osd_zero]
            set_property -dict [list CONFIG.CONST_VAL {0} CONFIG.CONST_WIDTH {1}] $zero
        }
        connect_bd_net [get_bd_pins xlconst_osd_zero/dout] \
            [get_bd_pins axi_vdma_osd/mm2s_fsync]
    }

    assign_bd_address -target_address_space /zynq_ultra_ps_e_0/Data \
        [get_bd_addr_segs axi_vdma_osd/S_AXI_LITE/Reg] \
        -range 64K -offset 0xA0070000
    assign_bd_address -target_address_space /zynq_ultra_ps_e_0/Data \
        [get_bd_addr_segs axi_uartlite_0/S_AXI/Reg] \
        -range 4K -offset 0xA0080000
    assign_bd_address -target_address_space /zynq_ultra_ps_e_0/Data \
        [get_bd_addr_segs osd_blend_0/S_AXI/Reg] \
        -range 4K -offset 0xA0090000
    assign_bd_address -target_address_space [get_bd_addr_spaces axi_vdma_osd/Data_MM2S] \
        [get_bd_addr_segs zynq_ultra_ps_e_0/SAXIGP5/HP3_DDR_LOW] \
        -range 2G -offset 0x00000000
    set ocm [get_bd_addr_segs -quiet axi_vdma_osd/Data_MM2S/SEG_zynq_ultra_ps_e_0_HP3_LPS_OCM]
    if {[llength $ocm]} {
        exclude_bd_addr_seg $ocm
    }
    connect_pl_irqs
    puts "INFO: OSD/UART cells added"
}

if {![info exists ::osd_uart_lib_only]} {
    set bd_file [get_files -quiet */zynq_imgproc_bd.bd]
    if {$bd_file eq ""} {
        return -code error "zynq_imgproc_bd.bd not in the current project"
    }
    open_bd_design $bd_file
    add_osd_uart_cells
    validate_bd_design
    save_bd_design
    generate_target all [get_files $bd_file]
    puts "INFO: OSD/UART BD saved and output products generated"
}
