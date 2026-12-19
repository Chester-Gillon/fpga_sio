/*
 * @file vd100_sfp_management_menu.c
 * @date 18 Jan 2026
 * @author Chester Gillon
 * @brief Menu driven program perform SFP management, which uses the IIC IP with a direct connection for I2C interface
 * @details
 *   Created to test the VD100_10G_ether_dual design. This has limited SFP management options:
 *   a. While the board has two SFP ports, only SFP1 has the I2C pins connected.
 *   b. Only slow speed signal connected to FPGA pins for SFP1 and SFP2 is the TX_DISABLE
 *      (via a transistor which inverts the polarity so displayed as a TX_ENABLE).
 *
 *   Implemented as a menu to keep the VFIO device open in case the settings get reset on VFIO device close.
 *   Consider investigating the effect of the PCIe Interface "Reset Source" in the DMA Bridge IP.
 */

#include "fpga_sio_pci_ids.h"
#include "vfio_access.h"
#include "vfio_bitops.h"
#include "sfp_management_registers.h"

#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <stdio.h>
#include <math.h>


/* GPIO bit numbers */
#define SFP1_TX_ENABLE VFIO_BIT(0)
#define SFP2_TX_ENABLE VFIO_BIT(1)


/**
 * @brief Read option text from standard input, trimming any leading and trailing whitespace.
 * @param[out] text The text read, with any leading or trailing white space removed.
 */
#define TEXT_OPTION_LEN 16
static void read_option_text (char text[const TEXT_OPTION_LEN])
{
    size_t len;

    fgets (text, TEXT_OPTION_LEN, stdin);

    /* Trim leading whitespace */
    while ((text[0] != '\0') && isspace (text[0]))
    {
        memmove (&text[0], &text[1], strlen (text));
    }

    /* Trim trailing whitespace */
    len = strlen (text);
    while ((len > 0) && isspace (text[len - 1]))
    {
        text[len - 1] = '\0';
        len--;
    }
}


/**
 * @brief Toggle the Tx Enable for one SFP port
 * @param[in,out] management_regs The SFP management registers, containing the GPIO registers
 * @param[in] bit_toggle_mask Specifies which Tx Enable to toggle
 */
static void toggle_sfp_tx_enable (sfp_management_registers_t *const management_regs, const uint32_t bit_toggle_mask)
{
    uint32_t gpio_value = read_reg32 (management_regs->gpio_input, 0);
    gpio_value ^= bit_toggle_mask;
    write_reg32 (management_regs->gpio_output, 0, gpio_value);
}


/**
 * @brief Perform the top level menu for SFP management
 * @param[in,out] vfio_device The device to perform SFP management for
 */
static void sfp_management_menu (vfio_device_t *const vfio_device)
{
    sfp_management_registers_t management_regs;
    char text[TEXT_OPTION_LEN];
    char junk;
    uint32_t menu_option;
    bool valid_option;
    bool exit_requested;
    bool display_menu;
    bool display_gpios;
    iic_transfer_status_t transfer_status;

    const uint32_t peripherals_bar_index = 0;
    const size_t gpio_input_offset = 0x0;
    const size_t gpio_output_offset = 0x8;
    const size_t gpio_base_offset     = 0x10000;
    const size_t iic_base_offset      = 0x11000;
    const size_t iic_frame_size       = 0x01000;

    management_regs.gpio_input =
            map_vfio_registers_block (vfio_device, peripherals_bar_index, gpio_base_offset + gpio_input_offset, sizeof (uint32_t));
    management_regs.gpio_output =
            map_vfio_registers_block (vfio_device, peripherals_bar_index, gpio_base_offset + gpio_output_offset, sizeof (uint32_t));
    management_regs.iic_regs =
            map_vfio_registers_block (vfio_device, peripherals_bar_index, iic_base_offset, iic_frame_size);
    transfer_status = iic_initialise_controller (&management_regs.iic_controller, management_regs.iic_regs);
    if (transfer_status != IIC_TRANSFER_STATUS_SUCCESS)
    {
        printf ("IIC controller initialisation failed\n");
        exit (EXIT_FAILURE);
    }

    display_menu = true;
    display_gpios = true;
    do
    {
        exit_requested = false;
        if (display_gpios || display_menu)
        {
            const uint32_t input_reg = read_reg32 (management_regs.gpio_input, 0);

            printf ("SFP1 Tx %s  SFP2 Tx %s\n",
                    (input_reg & SFP1_TX_ENABLE) ? "Enabled " : "Disabled",
                    (input_reg & SFP2_TX_ENABLE) ? "Enabled " : "Disabled");
            display_gpios = false;
        }

        if (display_menu)
        {
            printf ("Menu:\n");
            printf ("0: Display module information\n");
            printf ("1: Toggle SFP1 Tx Enable\n");
            printf ("2: Toggle SFP2 Tx Enable\n");
            printf ("98: Display menu\n");
            printf ("99: Exit\n");
            display_menu = false;
        }

        printf ("Option >");
        read_option_text (text);
        const int num_items = sscanf (text, "%u%c", &menu_option, &junk);
        valid_option = num_items == 1;
        if (valid_option)
        {
            switch (menu_option)
            {
            case 0:
                display_module_information (&management_regs);
                break;

            case 1:
                toggle_sfp_tx_enable (&management_regs, SFP1_TX_ENABLE);
                display_gpios = true;
                break;

            case 2:
                toggle_sfp_tx_enable (&management_regs, SFP2_TX_ENABLE);
                display_gpios = true;
                break;

            case 98:
                display_menu = true;
                break;

            case 99:
                exit_requested = true;
                break;

            default:
                valid_option = false;
                break;

            }
        }
    } while (!exit_requested);
}


int main (int argc, char *argv[])
{
    vfio_devices_t vfio_devices;

    /* Filters for the FPGA devices tested */
    const vfio_pci_device_identity_filter_t filters[] =
    {
        {
            .vendor_id = FPGA_SIO_VENDOR_ID,
            .device_id = VFIO_PCI_DEVICE_FILTER_ANY,
            .subsystem_vendor_id = FPGA_SIO_SUBVENDOR_ID,
            .subsystem_device_id = FPGA_SIO_SUBDEVICE_ID_VD100_10G_ETHER_DUAL,
            .dma_capability = VFIO_DEVICE_DMA_CAPABILITY_NONE
        },
        {
            .vendor_id = FPGA_SIO_VENDOR_ID,
            .device_id = VFIO_PCI_DEVICE_FILTER_ANY,
            .subsystem_vendor_id = FPGA_SIO_SUBVENDOR_ID,
            .subsystem_device_id = FPGA_SIO_SUBDEVICE_ID_VD100_25G_ETHER_DUAL,
            .dma_capability = VFIO_DEVICE_DMA_CAPABILITY_NONE
        },
        {
            .vendor_id = FPGA_SIO_VENDOR_ID,
            .device_id = VFIO_PCI_DEVICE_FILTER_ANY,
            .subsystem_vendor_id = FPGA_SIO_SUBVENDOR_ID,
            .subsystem_device_id = FPGA_SIO_SUBDEVICE_ID_VD100_40G_ETHER,
            .dma_capability = VFIO_DEVICE_DMA_CAPABILITY_A64
        }
    };
    const size_t num_filters = sizeof (filters) / sizeof (filters[0]);

    /* Open PCI devices supported by the test */
    open_vfio_devices_matching_filter (&vfio_devices, num_filters, filters);

    if (vfio_devices.num_devices > 0)
    {
        if (vfio_devices.num_devices > 1)
        {
            printf ("%u devices found, only using the 1st one\n", vfio_devices.num_devices);
        }
        sfp_management_menu (&vfio_devices.devices[0]);
    }
    else
    {
        printf ("No compatible device found\n");
    }

    close_vfio_devices (&vfio_devices);

    return EXIT_SUCCESS;
}

