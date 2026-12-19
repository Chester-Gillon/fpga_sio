/*
 * @file identify_pcie_fpga_design.h
 * @date 10 Sep 2023
 * @author Chester Gillon
 * @brief Defines an interface to identity FPGA designs with a PCIe interface
 */

#ifndef IDENTIFY_PCIE_FPGA_DESIGN_H_
#define IDENTIFY_PCIE_FPGA_DESIGN_H_

#include "vfio_access.h"


/* Defines the string length, including trailing null, to hold a formatted timestamp of the form MM/DD/YYYY hh:mm:ss */
#define USER_ACCESS_TIMESTAMP_LEN 20


/* For FPGA_DESIGN_LITEFURY_PROJECT0 and FPGA_DESIGN_NITEFURY_PROJECT0.
 * Defined in the include file since some of the GPIO ports are for use by external programs.
 * This library only uses GPIOs to identify the design type and revision. */
#define FURY_PROJECT0_AXI_PERIPHERALS_BAR 0
#define FURY_PROJECT0_DMA_BRIDGE_BAR      2

/* Offsets in FURY_PROJECT0_AXI_PERIPHERALS_BAR */
#define FURY_PROJECT0_GPIO_0_BASE_OFFSET    0x0000
#define FURY_PROJECT0_GPIO_1_BASE_OFFSET    0x1000
#define FURY_PROJECT0_GPIO_2_BASE_OFFSET    0x2000
#define FURY_PROJECT0_XADC_WIZ_BASE_OFFSET  0x3000
#define FURY_PROJECT0_QUAD_SPI_BASE_OFFSET 0x10000

/* Frame size of each of the above peripherals */
#define FURY_PROJECT0_PERIPHERAL_FRAME_SIZE 0x1000


/* Used to enumerate the FPGA designs which this library can identify */
typedef enum
{
    /* fpga_tests/dma_blkram which uses DMA/Bridge Subsystem to access block RAM */
    FPGA_DESIGN_DMA_BLKRAM,

    /* fpga_tests/i2c_probe/ which contains:
     * a. I2C controller, both the Xilinx "AXI IIC Bus Interface" IP and a GPIO based bit-banged interface.
     * b. Quad SPI connected to the configuration flash.
     * c. XADC
     */
    FPGA_DESIGN_I2C_PROBE,

    /* fpga_tests/TOSING_160T_dma_ddr3 which contains:
     * a. DMA/Bridge Subsystem to access 1GB of DDR3
     * b. Quad SPI connected to the configuration flash.
     * c. XADC
     */
    FPGA_DESIGN_TOSING_160T_DMA_DDR3,

    /* The Project-0 sample projects for the RHS Research LiteFury and Nitefury which contains:
     * a. DMA/Bridge Subsystem to access DDR3
     * b. Quad SPI connected to the configuration flash.
     * c. XADC
     * d. GPIOs. Only used by this library to identify the revision of the design.
     */
    FPGA_DESIGN_LITEFURY_PROJECT0,
    FPGA_DESIGN_NITEFURY_PROJECT0,

    /* fpga_tests/TEF1001_dma_ddr3 which contains:
     * a. DMA/Bridge Subsystem to access 8GB of DDR3
     * b. Quad SPI connected to the configuration flash.
     * c. XADC
     * d. I2C controller, both the Xilinx "AXI IIC Bus Interface" IP and a GPIO based bit-banged interface. */
    FPGA_DESIGN_TEF1001_DMA_DDR3,

    /* fpga_tests/NiteFury_dma_ddr3 which contains:
     * a. DMA/Bridge Subsystem to access 1GB of DDR3 memory.
     * b. Access a Quad SPI connected to the FPGA configuration flash.
     * c. Access the XADC - internal sensors and one external input. */
    FPGA_DESIGN_NITEFURY_DMA_DDR3,

    /* fpga_tests/TEF1001_dma_stream_loopback which contains:
     * a. DMA/Bridge Subsystem loopback of two AXI streams via a AXI4-Stream Switch with register based routing.
     * b. Access a Quad SPI connected to the FPGA configuration flash.
     * c. Access the XADC (internal sensors only).
     * d. Access the I2C bus, using either a AXI IIC Bus Interface PG090 and AXI GPIO PG144
     *    in the same way as the i2c_probe (FPGA_SIO_SUBDEVICE_ID_I2C_PROBE) design. */
    FPGA_DESIGN_TEF1001_DMA_STREAM_LOOPBACK,

    /* fpga_tests/NiteFury_dma_stream_loopback which contains:
     * a. DMA/Bridge Subsystem loopback of two AXI streams via a AXI4-Stream Switch with register based routing.
     * b. Access a Quad SPI connected to the FPGA configuration flash.
     * c. Access the XADC - internal sensors and one external input. */
    FPGA_DESIGN_NITEFURY_DMA_STREAM_LOOPBACK,

    /* fpga_tests/TOSING_160T_dma_stream_loopback which contains:
     * a. DMA/Bridge Subsystem loopback of two AXI streams via a AXI4-Stream Switch with register based routing.
     * b. Quad SPI connected to the configuration flash.
     * c. XADC
     */
    FPGA_DESIGN_TOSING_160T_DMA_STREAM_LOOPBACK,

    /* fpga_tests/XCKU5P_DUAL_QSFP_dma_stream_loopback which contains:
     * a. DMA/Bridge Subsystem loopback of four AXI streams via a AXI4-Stream Switch with register based routing.
     * b. Quad SPI connected to the configuration flash.
     * c. Access the SYSMON (internal sensors only).
     * d. GPIO input to read user access FPGA build time. */
    FPGA_DESIGN_XCKU5P_DUAL_QSFP_DMA_STREAM_LOOPBACK,

    /* fpga_tests/XCKU5P_DUAL_QSFP_dma_ram which contains:
     * a. DMA/Bridge Subsystem to access 2MB of URAM.
     * b. Access a Quad SPI connected to the FPGA configuration flash.
     * c. Access the SYSMON (internal sensors only) */
    FPGA_DESIGN_XCKU5P_DUAL_QSFP_DMA_RAM,

    /* fpga_tests/XCKU5P_DUAL_QSFP_qdma_ram which contains:
     * a. Access 2MB of internal memory connected to the QDMA. The QDMA registers are in BAR 0 on all physical functions.
     * c. Each of the 4 physical functions is assigned a different subdevice ID and can access different peripherals.
     *    The assigned peripherals on BAR 2 are
     *    PF0 : Quad SPI connected to the FPGA configuration flash
     *    PF1 : SYSMON (internal sensors only)
     *    PF2 : GPIO input to read user access FPGA build times
     *    PF3 : 16550 UART, which has internal loopback
     */
    FPGA_DESIGN_XCKU5P_DUAL_QSFP_QDMA_RAM_QUAD_SPI,    /* PF0 */
    FPGA_DESIGN_XCKU5P_DUAL_QSFP_QDMA_RAM_SYSMON,      /* PF1 */
    FPGA_DESIGN_XCKU5P_DUAL_QSFP_QDMA_RAM_USER_ACCESS, /* PF2 */
    FPGA_DESIGN_XCKU5P_DUAL_QSFP_QDMA_RAM_UART,        /* PF3 */

    /* fpga_tests/XCKU5P_DUAL_QSFP_dma_stream_fixed_data which contains:
     * a. Four AXI streams with fixed data to try and maximum DMA throughput:
     *    - C2H have a fixed data value always ready.
     *    - H2C just asserts TREADY and doesn't do anything with the data.
     * b. Access a Quad SPI connected to the FPGA configuration flash.
     * c. Access the SYSMON (internal sensors only) */
    FPGA_DESIGN_XCKU5P_DUAL_QSFP_DMA_STREAM_FIXED_DATA,

    /* fpga_tests/TEF1001_dma_stream_fixed_data which contains:
     * a. Two AXI streams with fixed data to try and maximum DMA throughput:
     *    - C2H have a fixed data value always ready.
     *    - H2C just asserts TREADY and doesn't do anything with the data.
     * b. Access a Quad SPI connected to the FPGA configuration flash.
     * c. Access the XADC (internal sensors only).
     * d. Access the I2C bus, using either a AXI IIC Bus Interface PG090 and AXI GPIO PG144
     *    in the same way as the i2c_probe (FPGA_SIO_SUBDEVICE_ID_I2C_PROBE) design. */
    FPGA_DESIGN_TEF1001_DMA_STREAM_FIXED_DATA,

    /* fpga_tests/NiteFury_dma_stream_fixed_data which contains:
     * a. Two AXI streams with fixed data to try and maximum DMA throughput:
     *    - C2H have a fixed data value always ready.
     *    - H2C just asserts TREADY and doesn't do anything with the data.
     * b. Access a Quad SPI connected to the FPGA configuration flash.
     * c. Access the XADC - internal sensors and one external input. */
    FPGA_DESIGN_NITEFURY_DMA_STREAM_FIXED_DATA,

    /* fpga_tests/TOSING_160T_dma_stream_fixed_data which contains:
     * a. Two AXI streams with fixed data to try and maximum DMA throughput:
     *    - C2H have a fixed data value always ready.
     *    - H2C just asserts TREADY and doesn't do anything with the data.
     * b. Quad SPI connected to the configuration flash.
     * c. XADC
     */
    FPGA_DESIGN_TOSING_160T_DMA_STREAM_FIXED_DATA,

    /* fpga_tests/XCKU5P_DUAL_QSFP_ibert_4.166 which uses IBERT for testing the QSFP.
     * The IBERT core is accessed over JTAG, rather via PCIe.
     *
     * There is a DMA Bridge with the following memory mapped peripherals:
     * a. Management of each QSFP port via:
     *    - AXI IIC Bus Interface
     *    - GPIO for the discrete signals
     * b. Access a Quad SPI connected to the FPGA configuration flash.
     * c. Access the SYSMON (internal sensors only) */
    FPGA_DESIGN_XCKU5P_DUAL_QSFP_IBERT,

    /* fpga_tests/TEF1001_ddr3_throughput which uses the AXI Memory Mapped to PCI Express block to access:
     * a. Access the AXI DMA block to transfer between 8GB of DDR3 memory and stream sources/sinks.
     * b. Access the XADC (internal sensors only). */
    FPGA_DESIGN_TEF1001_DDR3_THROUGHPUT,

    /* fpga_tests/XCKU5P_DUAL_QSFP_dma_stream_crc64 which contains:
     * a. DMA/Bridge Subsystem access to four AXI streams which perform a CRC64 calculation.
     * b. Quad SPI connected to the configuration flash.
     * c. SYSMON */
    FPGA_DESIGN_XCKU5P_DUAL_QSFP_DMA_STREAM_CRC64,

    /* fpga_tests/TEF1001_dma_stream_crc64 which contains:
     * a. DMA/Bridge Subsystem access to two AXI streams which perform a CRC64 calculation.
     * b. Access a Quad SPI connected to the FPGA configuration flash.
     * c. Access the XADC (internal sensors only).
     * d. Access the I2C bus, using either a AXI IIC Bus Interface PG090 and AXI GPIO PG144
     *    in the same way as the i2c_probe (FPGA_SIO_SUBDEVICE_ID_I2C_PROBE) design. */
    FPGA_DESIGN_TEF1001_DMA_STREAM_CRC64,

    /* fpga_tests/TOSING_160T_dma_stream_crc64 which contains:
     * a. DMA/Bridge Subsystem access to two AXI streams which perform a CRC64 calculation.
     * b. Quad SPI connected to the configuration flash.
     * c. XADC
     */
    FPGA_DESIGN_TOSING_160T_DMA_STREAM_CRC64,

    /* fpga_tests/NiteFury_dma_stream_crc64 which contains:
     * a. DMA/Bridge Subsystem access to two AXI streams which perform a CRC64 calculation.
     * b. Access a Quad SPI connected to the FPGA configuration flash.
     * c. Access the XADC - internal sensors and one external input. */
    FPGA_DESIGN_NITEFURY_DMA_STREAM_CRC64,

    /* fpga_tests/AS02MC04_dma_stream_crc64 which contains:
     * a. DMA/Bridge Subsystem access to four AXI streams which perform a CRC64 calculation.
     * b. Quad SPI connected to the configuration flash.
     * c. SYSMON */
    FPGA_DESIGN_AS02MC04_DMA_STREAM_CRC64,

    /* fpga_tests/AS02MC04_enum/<designs_with_different_PCIe_configuration> which contains:
     * a. DMA/Bridge Subsystem to contain only a AXI peripheral to read the user access timestamp.
     * b. Have different revisions for investigating how to enumerate for x8 width. */
    FPGA_DESIGN_AS02MC04_ENUM,

    /* fpga_tests/U200_enum/<designs_with_different_PCIe_configuration> which contains:
     * a. DMA/Bridge Subsystem to contain only a AXI peripheral to read the user access timestamp.
     * b. Have different revisions to investigating to enumerate for x8 width and bifurcation. */
    FPGA_DESIGN_U200_ENUM,

    /* fpga_tests/U200_100G_ether_simplex_tx which contains:
     * a. DMA/Bridge Subsystem access to two AXI streams which transmit 100G Ethernet.
     * b. Memory mapped Ethernet including control and statistics registers.
     * c. The CMS subsystem for management of the QSFP ports.
     * d. Access the SYSMON on all 3 SLRs (internal sensors only).
     * e. Access a Quad SPI connected to the FPGA configuration flash.
     * f. Access registers used to read the UltraScale DNA. */
    FPGA_DESIGN_U200_100G_ETHER_SIMPLEX_TX,

    /* fpga_tests/U200_dma_stream_crc64 which contains:
     * a. DMA/Bridge Subsystem access to four AXI streams which perform a CRC64 calculation.
     * b. Quad SPI connected to the configuration flash.
     * c. SYSMON on all 3 SLRs */
    FPGA_DESIGN_U200_DMA_STREAM_CRC64,

    /* U200_ibert_100G_ether which contains:
     * a. The CMS subsystem for management of the QSFP ports.
     * b. Access the SYSMON on all 3 SLRs (internal sensors only).
     * c. Access GPIOs to control Refclk frequency selection.
     * d. Access a Quad SPI connected to the FPGA configuration flash. */
    FPGA_DESIGN_U200_IBERT_100G_ETHER,

    /* Xilinx example project https://github.com/Xilinx/open-nic-shell */
    FPGA_DESIGN_OPEN_NIC,

    /* Example for the XCKU5P_SINGLE_QSFP board, which was programmed into flash on delivery. Contains:
     * a. DMA/Bridge Subsystem access to 2GB of DDR4 memory. */
    FPGA_DESIGN_XCKU5P_PCIE_DDR4_ETH,

    /* fpga_tests/VD100_enum/<designs_with_different_PCIe_configuration> which contains:
     * a. Have different revisions to investigating enumerating for different link speeds. */
    FPGA_DESIGN_VD100_ENUM,

    /* fpga_tests/VD100_dma_stream_crc64 which contains:
     * a. DMA/Bridge Subsystem access to four AXI streams which perform a CRC64 calculation. */
    FPGA_DESIGN_VD100_DMA_STREAM_CRC64,

    /* fpga_tests/VD100_dma_stream_loopback which contains:
     * a. DMA/Bridge Subsystem loopback of four AXI streams via a AXI4-Stream Switch with register based routing. */
    FPGA_DESIGN_VD100_DMA_STREAM_LOOPBACK,

    /* fpga_tests/VD100_dma_ddr4 which contains:
     * a. DMA/Bridge Subsystem to access 4GB of DDR4 memory. */
    FPGA_DESIGN_VD100_DMA_DDR4,

    /* fpga_tests/VD100_qdma_ddr4 which contains:
     * a. QDMA Subsystem to access 4GB of DDR4 memory.
     * b. Have four functions which are identical (for investigating allocating different queues to each function). */
    FPGA_DESIGN_VD100_QDMA_DDR4,

    /* fpga_tests/U200_qmda_ram which contains:
     * a. QDMA Subsystem to access 8MB of internal memory.
     * b. GPIO input to read user access FPGA build time. */
    FPGA_DESIGN_U200_QDMA_RAM,

    /* fpga_tests/VD100_10G_ether_dual which contains:
     * a. XDMA access to two AXI4 streams connected to 10 GbE ports in MRMAC.
     * b. GPIOs for SFP Tx Enable signals.
     * c. AXI IIC Bus Interface to SFP1 (board only connects the I2C interface to the SFP1 module). */
    FPGA_DESIGN_VD100_10G_ETHER_DUAL,

    /* VMK180_100G_ether which contains:
     * a. XDMA access to AXI4 stream connected to 100 GbE port in MRMAC
     * b. GPIOs for QSFP signals. */
    FPGA_DESIGN_VMK180_100G_ETHER,

    /* fpga_tests/VD100_25G_ether_dual which contains:
     * a. XDMA access to two AXI4 streams connected to 25 GbE ports in MRMAC.
     * b. GPIOs for SFP Tx Enable signals.
     * c. AXI IIC Bus Interface to SFP1 (board only connects the I2C interface to the SFP1 module). */
    FPGA_DESIGN_VD100_25G_ETHER_DUAL,

    /* fpga_tests/U200_100G_ether_duplex which contains:
    * a. DMA/Bridge Subsystem access to two AXI streams which transmit/receive 100G Ethernet.
    * b. Memory mapped Ethernet including control and statistics registers.
    * c. The CMS subsystem for management of the QSFP ports.
    * d. Access the SYSMON on all 3 SLRs (internal sensors only).
    * e. Access a Quad SPI connected to the FPGA configuration flash.
    * f. Access registers used to read the UltraScale DNA. */
    FPGA_DESIGN_U200_100G_ETHER_DUPLEX,

    /* fpga_tests/AS02MC04_qdma_enum/<designs_with_different_PCIe_configuration> which contains:
     * a. QDMA Subsystem to contain only a AXI peripheral to read the user access timestamp.
     * b. Have different revisions to investigating to enumerate for x8 width. */
    FPGA_DESIGN_AS02MC04_QDMA_ENUM,

    /* fpga_tests/VD100_40G_ether which contains:
     * a. XDMA access to AXI4 streams connected to one 40 GbE port in MRMAC.
     * b. GPIOs for SFP Tx Enable signals.
     * c. AXI IIC Bus Interface to SFP1 (board only connects the I2C interface to the SFP1 module). */
    FPGA_DESIGN_VD100_40G_ETHER,

    /* fpga_tests/XCKU5P_SINGLE_QSFP_dma_stream_loopback which contains:
     * a. DMA/Bridge Subsystem loopback of four AXI streams via a AXI4-Stream Switch with register based routing.
     * b. Quad SPI connected to the configuration flash.
     * c. Access the SYSMON (internal sensors only).
     * d. GPIO input to read user access FPGA build time.
     * e. Access registers used to read the UltraScale DNA. */
    FPGA_DESIGN_XCKU5P_SINGLE_QSFP_DMA_STREAM_LOOPBACK,

    /* fpga_tests/XCKU5P_SINGLE_QSFP_dma_ddr4 which contains:
     * a. DMA/Bridge Subsystem to Access 4GB of DDR4 memory.
     * b. Quad SPI connected to the configuration flash.
     * c. Access the SYSMON (internal sensors only).
     * d. GPIO input to read user access FPGA build time.
     * e. Access registers used to read the UltraScale DNA. */
    FPGA_DESIGN_XCKU5P_SINGLE_QSFP_DMA_DDR4,

    /* fpga_tests/U200_dma_ddr4 which contains:
     * a. DMA/Bridge Subsystem to Access 64GB of DDR4 memory.
     * b. The DDR4 is split into four channels of 32GB, each with their own ECC control registers.
     * c. Contain only a AXI peripheral to read the user access timestamp.
     * d. The CMS subsystem for management.
     * e. Access the SYSMON on all 3 SLRs (internal sensors only).
     * f. Access a Quad SPI connected to the FPGA configuration flash.
     * g. Access registers used to read the UltraScale DNA. */
    FPGA_DESIGN_U200_DMA_DDR4,

    /* fpga_tests/U200_slr_ids which uses the DMA/Bridge Subsystem to:
     * a. Contain a AXI peripheral to read the user access timestamp.
     * b. Access registers used to read the UltraScale DNA for all SLRs */
    FPGA_DESIGN_U200_SLR_IDS,

    /* fpga_tests/XCKU5P_SINGLE_QSFP_PLX_enum which uses the DMA/Bridge Subsystem to:
     * a. Contain a AXI peripheral to read the user access timestamp.
     * b. AAccess the SYSMON (internal sensors only).
     * c. Loopback between the XMDA streams.
     * d. Have PCIe identities which match the General Standards SIO4BX2 card, to test binding a signed Windows driver
     *    to the design to try accessing under Windows. */
    FPGA_DESIGN_XCKU5P_SINGLE_QSFP_PLX_ENUM,

    /* fpga_tests/AS02MC04_10G_ether which uses the DMA/Bridge Subsystem to:
      * a. XDMA access to two AXI4 streams connected to 10 GbE ports in 10G/25G Ethernet Subsystem configured as PCS/PMA mode.
      * b. Access control / status / statistics registers for the 10G/25G Ethernet Subsystem.
      * c. Access GPIO inputs for SFP discrete inputs.
      * d. Access IIC for SFP modules.
      * e. Contain a AXI peripheral to read the user access timestamp.
      * f. AXI4-Stream Switch with register based routing to connect between the XDMA and 10G/25G Ethernet Subsystem ports. */
    FPGA_DESIGN_AS02MC04_10G_ETHER,

    FPGA_DESIGN_ARRAY_SIZE
} fpga_design_id_t;


extern const char *const fpga_design_names[FPGA_DESIGN_ARRAY_SIZE];


extern const uint32_t crc64_stream_tdata_width_bytes[FPGA_DESIGN_ARRAY_SIZE];


/* The possible CMAC features which be configured for a port, to allow the software to determine supported operations.
 * Can't find any CMAC registers which indicate which features are configured, so specified for the design. */
typedef enum
{
    CMAC_FEATURE_PACKET_RX, /* Operation is Duplex or Simplex RX */
    CMAC_FEATURE_PACKET_TX, /* Operation is Duplex or Simplex TX */
    CMAC_FEATURE_RS_FEC,
    CMAC_FEATURE_TX_OTN,

    /* While not a feature within the CMAC, indicates if the design allows access to the DRP registers which provide additional
     * configuration over the control / status / statistics registers. */
    CMAC_FEATURE_DRP,

    CMAC_FEATURE_ARRAY_SIZE
} cmac_port_configured_features_t;


/* Defines one UltraScale+ 100G Ethernet (CMAC) port.
 * The Ethernet packet data is assumed to be transfered by the DMA/Bridge Subsystem */
#define MAX_CMAC_PORTS_PER_DESIGN 2
typedef struct
{
    /* When non-NULL the base of the mapped AXI4-lite registers for the control, status and statistics of the CMAC */
    uint8_t *cmac_control_status_statistics_regs;
    /* When non-NULL the base of the mapped registers for the dynamic reconfiguration port (DRP) of the CMAC.
     * Access to the DRP is via a DRP bridge in which the 16-bit DRP registers are accessed as the least significant 16-bits
     * of 32-bit accesses from the AXI side of the bridge. Each DRP register is at addresses 4 bytes apart from the AXI side. */
    uint8_t *cmac_drp_regs;
    /* Which features are configured in the design */
    bool configured_features[CMAC_FEATURE_ARRAY_SIZE];
} cmac_port_definition_t;


/* Defines one Versal Multirate Ethernet MAC Subsystem (MRMAC) block.
 * The Ethernet packet data is assumed to be transferred by the DMA/Bridge Subsystem.
 * Limitations are:
 * a. The receive stream can't indicate packets dropped, either completely or partially, due to no free FIFO space.
 * b. The receive stream can't indicate packets for which receive errors were flagged. */
#define NUM_MRMAC_PORTS 4
typedef struct
{
    /* When non-NULL the base of the mapped registers for the MRMAC Configuration registers, Status registers, and Statistics counters */
    uint8_t *regs;
    /* Indicates which ports can be used to transfer data. Assumes a static configuration of ports and their stream data paths,
     * rather than run-time re-configuration of the ports to support different data rates.
     *
     * Defined as an array index by port number since the used ports may not be adjacent. E.g. when the MRMAC is configured as dual
     * 50G ports, the used port numbers will be 0 and 2, since each 50G port uses the data path resources for two ports. */
    bool used_ports[NUM_MRMAC_PORTS];
} mrmac_block_definition_t;


/* Defines one 10G/25G Ethernet Subsystem port.
 * The Ethernet packet data is assumed to be transfered by the DMA/Bridge Subsystem.
 *
 * Where "xxv" is the term used in PG210 and the prefix for the generated IP.
 *
 * While the IIC and GPIO for SFP management are not part of the 10G/25G Ethernet Subsystem, they are included in the structure
 * to group the registers for one port. */
#define MAX_XXV_PORTS_PER_DESIGN 2
typedef struct
{
    /* When non-NULL the base of the mapped AXI4-lite registers for the control, status and statistics of the XXV */
    uint8_t *xxv_control_status_statistics_regs;
    /* When non-NULL the base of the mapped Xilinx IIC registers for the SFP module on the port */
    uint8_t *sfp_iic_regs;
    /* When non-NULL used to read the SFP discrete signals */
    uint8_t *sfp_gpio_input;
} xxv_port_definition_t;


/* The maximum number of SLRs in a device */
#define MAX_NUM_SLRS 4


/* Defines one identified design */
typedef struct
{
    /* The enumeration for the design */
    fpga_design_id_t design_id;
    /* This index into fpga_designs_t.designs[] this entry is for. For use by code which needs arrays per-design. */
    uint32_t design_index;
    /* Points at the underlying VFIO device */
    vfio_device_t *vfio_device;
    /* When true the DMA/Bridge Subsystem is present.
     * The actual number of channels can be queried from the Xilinx IP. */
    bool dma_bridge_present;
    /* Which BAR contains the DMA/Bridge Subsystem control registers */
    uint32_t dma_bridge_bar;
    /* The amount of memory addressed by the DMA/Bridge Subsystem, which also indicates the assumed DMA interface option:
     * a. A non-zero value means "AXI Memory Mapped".
     * b. A zero values means "AXI Stream". */
    size_t dma_bridge_memory_size_bytes;
    /* The base address of the memory addressable by the DMA/Bridge Subsystem.
     * Was added to support Versal systems where the memory is addressed using the System Address Map. */
    size_t dma_bridge_memory_base_address;
    /* When true the QDMA Subsystem is present.
     * The actual number of queues can be queried from the Xilinx IP. */
    bool qdma_present;
    /* Which BAR contains the QDMA control registers */
    uint32_t qdma_bridge_bar;
    /* When non-zero the amount of memory addressed by the QDMA Subsystem. */
    size_t qdma_memory_size_bytes;
    /* The base address of the memory addressable by the QDMA Subsystem */
    size_t qdma_memory_base_address;
    /* When non-NULL the base of the mapped registers for the Xilinx Quad SPI present in the design */
    uint8_t *quad_spi_regs;
    /* When non-NULL the base of the mapped registers for the XADC IP present in the design */
    uint8_t *xadc_regs;
    /* When non-NULL the base of the mapped registers for the SYSMON IP present in the design */
    uint8_t *sysmon_regs;
    /* The number of SYSMON slaves, which can be non-zero for SSI devices.
     * Haven't tried to automatically detect the number of SYSMON slaves since:
     * a. If doesn't seem to be specified if register addresses for SYSMON slaves not present return defined data.
     *    E.g. zeros for the configuration registers.
     * b. Some designs using SYSMON in non-SSI devices have the SYSMON frame size less than used for the SYSMON slaves. */
    uint32_t num_sysmon_slaves;
    /* When non-NULL the base of the mapped registers for the Xilinx AXI IIC IP present in the design */
    uint8_t *iic_regs;
    /* When non-NULL the base of the mapped register which contains the user access (AXSS register) which
     * contains timestamp embedded during the FPGA bitstream generation. */
    uint8_t *user_access;
    /* When non-NULL the base of the mapped GIO registers which are used to:
     * a. bit-bang an I2C interface on the TEF1001
     * b. Mux the I2C output pins between either the bit-banged GPIOs or Xilinx AXI IIC */
    uint8_t *bit_banged_i2c_gpio_regs;
    /* When non-NULL the base of the mapped registers used to control the routing of a AXI4-Stream Switch */
    uint8_t *axi_switch_regs;
    /* The number of ports on the AXI4-Stream Switch, as the registers don't define the number of ports configured in the IP. */
    uint32_t axi_switch_num_master_ports;
    uint32_t axi_switch_num_slave_ports;
    /* When true a CMS Subsystem is present.
     * Doesn't point at the mapped registers as part of the identification since the 256K register address space contains
     * some reserved sections. Albeit map_vfio_device_bar_before_use() maps the entire BAR so the software could still a bad
     * pointer to access a reserved section. */
    bool cms_subsystem_present;
    uint32_t cms_subsystem_bar_index;
    size_t cms_subsystem_base_offset;
    /* The number of CMAC ports in the design */
    uint32_t num_cmac_ports;
    /* Defines the CMAC ports in the design. The number of valid entries is given by num_cmac_ports */
    cmac_port_definition_t cmac_ports[MAX_CMAC_PORTS_PER_DESIGN];
    /* When non-NULL the base of the mapped registers used to read the UltraScale DNA.
     * Allows for one DNA register for each SLR, to see if the different DNA registers in multiple SLRs in one device
     * have different values or not. */
    uint8_t *ultrascale_dna_regs[MAX_NUM_SLRS];
    uint32_t num_ultrascale_dna_regs;
    /* Defines if a MRMAC block is present in the design */
    mrmac_block_definition_t mrmac;
    /* The number of XXV ports in the design */
    uint32_t num_xxv_ports;
    /* Defines the XXV ports in the design. The number of valid entries is given by num_xxv_ports */
    xxv_port_definition_t xxv_ports[MAX_XXV_PORTS_PER_DESIGN];
    /* For FPGA_DESIGN_LITEFURY_PROJECT0 or FPGA_DESIGN_NITEFURY_PROJECT0 gives the version of the board design */
    uint32_t board_version;
} fpga_design_t;


/* Contains the FPGA designs which have been identified on the PCIe bus */
typedef struct
{
    /* The underlying VFIO devices which have been opened, based upon the supported PCIe identities supported by this library */
    vfio_devices_t vfio_devices;
    /* The number of FPGA designed identified in vfio_devices */
    uint32_t num_identified_designs;
    /* The array of identified FPGA designs */
    fpga_design_t designs[MAX_VFIO_DEVICES];
} fpga_designs_t;


void identify_pcie_fpga_designs (fpga_designs_t *const designs);
void close_pcie_fpga_designs (fpga_designs_t *const designs);
void display_possible_fpga_designs (void);
void format_user_access_timestamp (const uint32_t user_access,
                                   char formatted_timestamp[const USER_ACCESS_TIMESTAMP_LEN]);
void display_design_present_peripheral (const fpga_design_t *const design,
                                        const char *const peripheral_name, const uint8_t *const peripheral_mapped_base);


#endif /* IDENTIFY_PCIE_FPGA_DESIGN_H_ */
