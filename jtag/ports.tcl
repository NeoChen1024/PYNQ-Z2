# Closes or opens the ports between the PS and the PL (docs/pl-interface.md). The PS keeps running.
#
#   xsdb ports.tcl close|open       prints "PORTS=close" or "PORTS=open" if the registers are correct
#
# While the PL has no complete configuration, its outputs to the PS are not defined, and the SPL
# leaves the level shifters of these outputs on. Thus a script that loads or clears the PL while the PS
# runs closes the ports first. It opens them only after DONE. Other scripts source this file with
# ::ports_only set, to get the procedures only.
proc write_ports {args} {
    # If the debug port of the PS is locked, there is no APU target, and this line fails.
    targets -set -nocase -filter {name =~ "APU*"}
    # SLCR_UNLOCK. Linux keeps the SLCR unlocked.
    mwr -force 0xF8000008 0xDF0D
    foreach {address value} $args {
        mwr -force $address $value
        set got [mrd -force -value $address]
        if {$got != $value} { error "$address reads $got, not $value" }
    }
}
# LVL_SHFTR_EN is 0xF8000900, FPGA_RST_CTRL is 0xF8000240. The values and the order are those of U-Boot
# (arch/arm/mach-zynq/slcr.c) and of Linux (drivers/fpga/zynq-fpga.c).
proc close_ports {} { write_ports 0xF8000240 0xF 0xF8000900 0x0 0xF8000900 0xA }
proc open_ports {} { write_ports 0xF8000900 0xF 0xF8000240 0x0 }
if {![info exists ::ports_only]} {
    set mode [lindex $argv 0]
    if {$mode ni {close open}} { error "usage: xsdb ports.tcl close|open" }
    set ::release_only 1
    source [file join [file dirname [info script]] release.tcl]
    connect
    ${mode}_ports
    release_cores
    disconnect
    puts "PORTS=$mode"
}
