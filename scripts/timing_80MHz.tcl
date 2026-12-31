# Builds the design with an 80 MHz clock (12.5 ns) and reports the timing.
# Usage: vivado -mode batch -source scripts/timing_80MHz.tcl [-tclargs <output folder>]

# main folder and output folder
set src [file normalize [file join [file dirname [info script]] ..]]
if {[llength $argv] > 0} {
    set out [file normalize [lindex $argv 0]]
} else {
    set out $src/build/timing_80MHz
}
file mkdir $out/slow

# copy of the pin file with a 12.5 ns clock
set f [open $src/fpga/cmoda7.xdc r]; set xdc [read $f]; close $f
regsub {create_clock -add -name sys_clk_pin -period 83.33 -waveform \{0 41.66\}} $xdc \
       {create_clock -add -name sys_clk_pin -period 12.5 -waveform {0 6.25}} xdc80
if {$xdc80 eq $xdc} { puts "ERROR: clock constraint not found in cmoda7.xdc"; exit 1 }
set f [open $out/cmoda7_80MHz.xdc w]; puts -nonewline $f $xdc80; close $f

# the program goes in the output folder
cd $out
file copy -force $src/selftest.mem $out/selftest.mem

# read the Verilog and the pins
foreach v [lsort [glob $src/rtl/*.v]] {
    read_verilog $v
}
read_xdc $out/cmoda7_80MHz.xdc

# synthesis
synth_design -top top_cmoda7 -part xc7a35tcpg236-1

# optimize, place and route
opt_design
place_design
phys_opt_design
route_design

# slowest path (setup) and fastest path (hold)
set s [get_timing_paths -max_paths 1 -nworst 1 -setup]
set h [get_timing_paths -max_paths 1 -nworst 1 -hold]
set wns [get_property SLACK $s]

# short summary, with the maximum frequency
set fo [open $out/result_80MHz.txt w]
foreach line [list \
    "clock          12.500 ns (80 MHz), slow corner, no timing exceptions" \
    "WNS            $wns ns" \
    "WHS            [get_property SLACK $h] ns" \
    "failing setup  [llength [get_timing_paths -max_paths 1000 -nworst 1 -setup -slack_lesser_than 0]]" \
    "failing hold   [llength [get_timing_paths -max_paths 1000 -nworst 1 -hold -slack_lesser_than 0]]" \
    "max frequency  [format %.1f [expr {1000.0 / (12.5 - $wns)}]] MHz  (1000 / (12.5 - WNS))" \
    "worst path     [get_property STARTPOINT_PIN $s] -> [get_property ENDPOINT_PIN $s]" \
    "               [get_property DATAPATH_DELAY $s] ns, [get_property LOGIC_LEVELS $s] logic levels" \
    "resources      LUT [llength [get_cells -hier -filter {REF_NAME =~ LUT*}]], FF [llength [get_cells -hier -filter {REF_NAME =~ FD*}]], DSP48 [llength [get_cells -hier -filter {REF_NAME == DSP48E1}]], BRAM [llength [get_cells -hier -filter {PRIMITIVE_TYPE =~ BMEM.*}]]" \
    ] { puts $fo $line; puts "RESULT80 $line" }
close $fo

# full reports
report_timing_summary -file $out/timing_summary_80MHz.rpt
report_timing -max_paths 10 -nworst 1 -setup -file $out/worst_paths_80MHz.rpt
report_utilization -file $out/utilization_80MHz.rpt

# final circuit with its delays, for simulation
write_verilog -mode timesim -nolib -sdf_anno true -force -sdf_file $out/slow/post.sdf $out/slow/post.v
write_sdf -mode timesim -process_corner slow -force $out/slow/post.sdf
puts "TIMING80_DONE"
