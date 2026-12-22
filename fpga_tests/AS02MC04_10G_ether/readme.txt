The AS02MC04_10G_ether design has dual 10G Ethernet ports using the "10G/25G Ethernet Subsystem" configured as PCS/PMA mode,
to be able to use the included Vivado license.

1. The XMDA is configured as PCIe Gen 3 x4 due to previous issues failing to enumerate when the AS02MC04 was configured as x4 width.
   Uses the PCIe constraints from ../AS02MC04_enum/gen3_x4_quad224_example_order/pcie.xdc

   The AXI data width was set to 256 bits, to reduce the clock to 125 MHz to ease meeting timing.
2. For the "10G/25G Ethernet Subsystem" block:
   a. For the configuration:
      - General:
        - Select Core: "Ethernet PCS/PMA 32-bit" 
          This is mode included with the Vivado licence.
          Initially "Ethernet PCS/PMA 64-bit" was chosen since while requires more logic for the AXI4 stream <-> MII conversion,
          is the only width supported for 25G, as a future variant project.
          When found complicated writing the axi4_stream_to_mii and mii_to_axi4_stream modules changed to "Ethernet PCS/PMA 32-bit"
        - Speed: "10.3125G"
        - Runtime Switchable mode: Unticked
        - Num of core: 2. Since the AS02MC04 has dual SFP28 connectors
      - Base R/KR Standard: BASE-R
        This is mode included with the Vivado licence.
      - Control and Statistics Interface
        - Select Include AXI4-Lite
        - Include Statistics Counters: Tick
          The PCS/PMA mode has a reduced set of statistics counters compared to with a MAC
      - GT Selection and Configuration
        - GT Location: Include GT subcore in core
        - GT RefClk: 156.25 MHz
      - Core to GT Association (matches the locations for the SFP lanes):
        - GT Type: GTY
        - GT Selection: Quad X0Y3
        - Lane-00: X0Y15
        - Lane-01: X0Y14
   b. For the non data path connections:
      - Connect gt_ref_clk to an interface port. Since differential no utility buffer required.
      - Connect gt_rx and gt_tx to interface ports for the SFP serdes pins.
      - Connect s_axi_* via AXI SmartConnect for register access.
      - Since the FIFO isn't include in PCS/PMA mode, as per PG210 connect:
        - rx_clk_out_0 to rx_core_clk_0
        - rx_clk_out_1 to rx_core_clk_1
      - Tie txoutclksel_in_* and rxoutclksel_in_* to b101 as per PG210.
        Following the schematic after synthesis these signals get connected to the TXOUTCLKSEL and RXOUTCLKSEL pins on the GYYE4_CHANNEL block.
        UltraScale Architecture GTY Transceivers User Guide (UG578) shows:
        - TXOUTCLKSEL[2:0] : 3'b101: TXPROGDIVCLK
        - RXOUTCLKSEL[2:0] : 3'b101: RXPROGDIVCLK 

        Looking at the configuration for the UltraScale FPGAs Transceivers Wizard which is generated as part of the
        10G/25G Ethernet Subsystem has:
        - TXOUTCLK source: TXPROGDIVCLK
        - RXOUTCLK source: RXPROGDIVCLK

        So, looks consistent for the output clock sources.
      - All resets connected to axi_aresetn from the XMDA, via an inverter.
      - Connect dclk which is the free-running GT DRP to the 100MHz differential oscillator on the AS02MC04, via a utility buffer.
      - Connect s_axi_aclk_* and s_axi_aresetn_* to XMDA. In PCS/PMA mode these are only used for register access.
      - Tie pm_tick_* to zero, since will use register access to control statistic register sampling.
      - Connect stat_rx_status_* via inverters to LEDs, which should indicate when the receive link is "up".
   c. For the data path connections created a data_and_sfp_control diagram, which an instance for each port:
      - Includes GPIO for SFP discrete inputs
      - Includes IIC for SFP I2C connections
      - Transmit data path is:
        - AXI Stream FIFO of 512 by 32 bytes, to convert from XMDA 125 MHz to MII Tx 312.5 MHz clock domain
        - AXI Stream Data Width Converter from 32 to 4 bytes
        - AXI Stream FIFO set to packet mode of 8192 by 4 bytes
        - axi4_stream_to_mii VHDL module to transmit an Ethernet frame using the payload from a AXI4 stream.
          The AXI4 stream must contain the FCS, since axi4_stream_to_mii for simplicity doesn't insert the FCS.
      - Receive data path is:
        - mii_to_axi4_stream VHDL module to output a AXI4 stream packet with the payload of the received Ethernet frame.
          The AXI4 stream contains the FCS, since mii_to_axi4_stream for simplicity doesn't check and remove the FCS.
        - AXI Stream FIFO of 16384 by 4 bytes
        - AXI Stream Data Width Converter from 4 to 32 bytes
        - AXI Stream FIFO of 512 by 32 bytes, to convert from MII Rx 312.5 MHz to XDMA 125 MHz clock domain.

      The design uses 36% of block RAM and 0% of Ultra RAM, so should be able to increase the FIFOs for Ethernet packets
      if required.

3. The XDMA memory mapped peripherals are:
   a.      0x0-  0xFFFF : 10G/25G Ethernet Subsystem registers for SFP1
   b. 0x1_0000-0x1_FFFF : 10G/25G Ethernet Subsystem registers for SFP2
   c. 0x2_0000-0x2_0FFF : GPIO for SFP1 discrete inputs. Bits are:
      0: sfp_npres
      1: sfp_tx_fault
      2: sfp_los

      The AS02MC04 isn't documented as connecting the SFP output control signals.
      The 10G/25G Ethernet Subsystem does have a 32-bit user register which is read-write and is the user_reg0_* port if needed
      to control per-port outputs.
   d. 0x2_1000-0x2_1FFF : IIC for SFP1
   e. 0x2_2000-0x2_2FFF : GPIO for SFP2 discrete inputs
   f. 0x2_3000-0x2_3FFF : IIC for SFP2
   g. 0x2_4000-0x2_4FFF : GPIO input for user access timestamp
   h. 0x2_5000-0x2_5FFF : AXI stream switch registers. Done to match VD100_10G_ether_dual.
      Slave switch ports:
      0: XDMA H2C_0
      1: XDMA H2C_1
      2: 10G port 0 receive
      3: 10G port 1 receive

      Master switch ports:
      0: 10G port 0 transmit
      1: 10G port 1 transmit
      2: XDMA C2H_0
      3: XDMA C2H_1

4. Added System ILAs to monitor the MII transmit and receive paths on both ports, in order to check what happens on the
   interfaces, including under possible link error conditions. ILA setup is:
   - Sample Data Depth: 16384
     Gives up to 64K bytes for packet data, although will also capture the framing so the actual captured payload bytes will be less.
   - Same number of comparators for all probe ports.
   - Selected 8 comparators, for say a comparator for each control and data lanes
   - Enable Capture Control
   - Enable Advanced Trigger

   When initially added the system ILAs timing wasn't met.
   Changing the implementation strategy from "Vivado Implementation Defaults" to Performance_RefinePlacement" allowed timing to be met.

