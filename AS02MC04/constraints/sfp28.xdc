# Based upon:
# - https://github.com/TiferKing/as02mc04_hack/blob/main/as02mc04/1.0/part0_pins.xml
# - https://github.com/fpganinja/taxi/blob/master/src/cndm/board/AS02MC04/fpga/syn/sfp28.xdc
# - https://github.com/fpganinja/taxi/blob/master/src/cndm/board/AS02MC04/fpga/syn/gpio.xdc
#
# SFP28 Interfaces
set_property PACKAGE_PIN B12 [get_ports {SFP_1_LED[0]}] ;# DS3
set_property PACKAGE_PIN C12 [get_ports {SFP_2_LED[0]}] ;# DS2

set_property PACKAGE_PIN K7 [get_ports sfp_mgt_refclk_clk_p]; # MGTREFCLK0P_227 from Y1

set_property PACKAGE_PIN B7 [get_ports sfp_tx_gt_port_0_p] ;# MGTYTXP3_227 GTYE4_CHANNEL_X0Y15 / GTYE4_COMMON_X0Y3
set_property PACKAGE_PIN D7 [get_ports sfp_tx_gt_port_1_p] ;# MGTYTXP2_227 GTYE4_CHANNEL_X0Y14 / GTYE4_COMMON_X0Y3

set_property -dict {IOSTANDARD LVCMOS33 SLEW SLOW DRIVE 12} [get_ports {SFP_1_LED[0]}]
set_property -dict {IOSTANDARD LVCMOS33 SLEW SLOW DRIVE 12} [get_ports {SFP_2_LED[0]}]

set_property -dict {LOC D14  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {SFP1_NPRES}]
set_property -dict {LOC E11  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {SFP2_NPRES}]
set_property -dict {LOC B14  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {SFP1_TX_FAULT}]
set_property -dict {LOC F9   IOSTANDARD LVCMOS33 PULLUP true} [get_ports {SFP2_TX_FAULT}]
set_property -dict {LOC D13  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {SFP1_LOS}]
set_property -dict {LOC E10  IOSTANDARD LVCMOS33 PULLUP true} [get_ports {SFP2_LOS}]
set_property -dict {LOC C13  IOSTANDARD LVCMOS33 SLEW SLOW DRIVE 12 PULLUP true} [get_ports {SFP1_I2C_scl_io}]
set_property -dict {LOC D10  IOSTANDARD LVCMOS33 SLEW SLOW DRIVE 12 PULLUP true} [get_ports {SFP2_I2C_scl_io}]
set_property -dict {LOC C14  IOSTANDARD LVCMOS33 SLEW SLOW DRIVE 12 PULLUP true} [get_ports {SFP1_I2C_sda_io}]
set_property -dict {LOC D11  IOSTANDARD LVCMOS33 SLEW SLOW DRIVE 12 PULLUP true} [get_ports {SFP2_I2C_sda_io}]