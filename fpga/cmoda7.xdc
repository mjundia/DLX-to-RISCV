#==============================================================================
# cmoda7.xdc -- constraints for top_cmoda7 (Digilent Cmod A7-35T)
#
# Pins from Digilent's Cmod-A7-Master.xdc; port names follow the board labels.
#
#   port    pin   board label   Digilent XDC name
#   clk     L17   12 MHz clock  sysclk
#   btn0    A18   BTN0          btn[0]
#   btn1    B18   BTN1          btn[1]
#   ld1     A17   LD1           led[0]
#   ld2     C16   LD2           led[1]
#   ld0_r   C17   LD0 red       led0_r
#   ld0_g   B16   LD0 green     led0_g
#   ld0_b   B17   LD0 blue      led0_b
#   uart_txd J18  UART to PC    uart_rxd_out
#==============================================================================

#------------------------------------------------------------------ clock
set_property -dict { PACKAGE_PIN L17  IOSTANDARD LVCMOS33 } [get_ports clk]
create_clock -add -name sys_clk_pin -period 83.33 -waveform {0 41.66} [get_ports clk]

#----------------------------------------------------------------- inputs
set_property -dict { PACKAGE_PIN A18  IOSTANDARD LVCMOS33 } [get_ports btn0]
set_property -dict { PACKAGE_PIN B18  IOSTANDARD LVCMOS33 } [get_ports btn1]

# Both are asynchronous to clk and are double-flopped in the RTL, so they
# carry no meaningful input timing.
set_false_path -from [get_ports {btn0 btn1}]

#------------------------------------------------------------------- LEDs
set_property -dict { PACKAGE_PIN A17  IOSTANDARD LVCMOS33 } [get_ports ld1]
set_property -dict { PACKAGE_PIN C16  IOSTANDARD LVCMOS33 } [get_ports ld2]
set_property -dict { PACKAGE_PIN C17  IOSTANDARD LVCMOS33 } [get_ports ld0_r]
set_property -dict { PACKAGE_PIN B16  IOSTANDARD LVCMOS33 } [get_ports ld0_g]
set_property -dict { PACKAGE_PIN B17  IOSTANDARD LVCMOS33 } [get_ports ld0_b]

# LEDs are read by a human eye; they have no timing requirement.
set_false_path -to [get_ports {ld1 ld2 ld0_r ld0_g ld0_b}]

#------------------------------------------------------------------- UART
# FPGA -> PC through the USB-UART bridge (Digilent's name: uart_rxd_out).
set_property -dict { PACKAGE_PIN J18  IOSTANDARD LVCMOS33 } [get_ports uart_txd]

# One bit lasts 8.7 us; the pin has no timing requirement against the clock.
set_false_path -to [get_ports uart_txd]

#--------------------------------------------------------------- bitstream
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
