# Build the programs for performing SFP management, for designs which test transceivers

project (sfp_management C)

add_library (sfp_management_registers "sfp_management_registers.c")

add_executable (vd100_sfp_management_menu "vd100_sfp_management_menu.c")
target_link_libraries (vd100_sfp_management_menu sfp_management_registers xilinx_axi_iic_transfers vfio_access m)

add_executable (as02mc04_sfp_management_menu "as02mc04_sfp_management_menu.c")
target_link_libraries (as02mc04_sfp_management_menu sfp_management_registers xilinx_axi_iic_transfers identify_pcie_fpga_design vfio_access m)