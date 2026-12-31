# Builds the bit file for one program.
# Usage: vivado -mode batch -source scripts/build_board.tcl -tclargs <program> [LED word]

# main folder and arguments
set src  [file normalize [file join [file dirname [info script]] ..]]
set prog [lindex $argv 0]
set pass [lindex $argv 1]

# LED word of the two known programs
if {$pass eq ""} {
    if {$prog eq "selftest"} { set pass 600D }
    if {$prog eq "sieve"}    { set pass 03E5 }
}
# stop if something is missing
if {$prog eq "" || $pass eq ""} { puts "ERROR: give the program name and its LED word"; exit 1 }
if {![file exists $src/$prog.mem]} { puts "ERROR: $prog.mem not found in $src"; exit 1 }

# output folder, with the program inside
set out $src/build/board_$prog
file mkdir $out
file copy -force $src/$prog.mem $out
cd $out

# read the Verilog and the pins
foreach v [lsort [glob $src/rtl/*.v]] { read_verilog $v }
read_xdc $src/fpga/cmoda7.xdc

# synthesis
synth_design -top top_cmoda7 -part xc7a35tcpg236-1 \
    -generic PROGRAM=$prog.mem -generic PASS_WORD=16'h$pass

# optimize, place and route
opt_design
place_design
route_design

# check the timing
set wns [get_property SLACK [get_timing_paths -setup]]
set whs [get_property SLACK [get_timing_paths -hold]]
if {$wns < 0 || $whs < 0} { puts "ERROR: timing not met (WNS $wns, WHS $whs)"; exit 1 }

# write the bit file
write_bitstream -force $out/$prog.bit
puts "BOARD BUILD DONE: $out/$prog.bit  (program $prog.mem, LED word $pass, slack $wns ns)"
