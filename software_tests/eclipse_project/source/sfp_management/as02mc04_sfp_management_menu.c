/*
 * @file as02mc04_sfp_management_menu.c
 * @date 17 Dec 2026
 * @author Chester Gillon
 * @brief Menu driven program perform SFP management, which uses the IIC IP with a direct connection for I2C interface
 * @brief
 *    Created to test AS02MC04_10G_ether which for both ports has:
 *    - I2C interface for SFP management
 *    - Read only GPIO for SFP discrete signals
 */

#include "fpga_sio_pci_ids.h"
#include "identify_pcie_fpga_design.h"
#include "vfio_access.h"
#include "vfio_bitops.h"
#include "sfp_management_registers.h"

#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <stdio.h>
#include <math.h>

#include <unistd.h>


/* GPIO bit numbers */
#define SFP_NPRES    VFIO_BIT (0)
#define SFP_TX_FAULT VFIO_BIT (1)
#define SFP_LOS      VFIO_BIT (2)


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
 * @brief Display the program usage and then exit
 * @param[in] program_name Name of the program from argv[0]
 */
static void display_usage (const char *const program_name)
{
    printf ("Usage %s: [-i <domain>:<bus>:<dev>.<func>]\n", program_name);
    printf ("\n");
    printf ("  -i only open using VFIO specific PCI device in the event that there is more than\n");
    printf ("     one PCI device which matches the identity filters.\n");

    exit (EXIT_FAILURE);
}


/**
 * @brief Read the command line arguments, exiting if an error in the arguments
 * @param[in] argc, argv Command line arguments passed to main
 */
static void read_command_line_arguments (const int argc, char *argv[])
{
    const char *const program_name = argv[0];
    const char *const optstring = "i:";
    int option;

    /* Process the command line arguments */
    option = getopt (argc, argv, optstring);
    while (option != -1)
    {
        switch (option)
        {
        case 'i':
            vfio_add_pci_device_location_filter (optarg);
            break;
        }

        option = getopt (argc, argv, optstring);
    }

    if (optind < argc)
    {
        printf ("Error: Unexpected nonoption (first %s)\n\n", argv[optind]);
        display_usage (program_name);
    }
}


/**
 * @brief Perform the top level menu for SFP management
 * @details
 *   Since AS02MC04_10G_ether doesn't have any SFP discrete output controls, and sfp_management_registers only reads from the
 *   SFP module, there is no need to select which port to operate on.
 * @param[in,out] xxv_design The design to perform SFP management for
 */
static void sfp_management_menu (fpga_design_t *const xxv_design)
{
    sfp_management_registers_t port_management_regs[MAX_XXV_PORTS_PER_DESIGN];
    uint32_t sfp_gpio_inputs[MAX_XXV_PORTS_PER_DESIGN];
    char text[TEXT_OPTION_LEN];
    char junk;
    uint32_t menu_option;
    bool valid_option;
    uint32_t port_index;
    iic_transfer_status_t transfer_status;
    bool exit_requested;
    bool display_menu;
    const struct
    {
        uint32_t bit_mask;
        const char *const name;
    } sfp_discrete_inputs[] =
    {
        {.bit_mask = SFP_NPRES,    .name = "sfp_npres   "},
        {.bit_mask = SFP_TX_FAULT, .name = "sfp_tx_fault"},
        {.bit_mask = SFP_LOS,      .name = "sfp_los     "}
    };

    /* Initialise the SFP port management registers */
    for (port_index = 0; port_index < xxv_design->num_xxv_ports; port_index++)
    {
        xxv_port_definition_t *const xxv_port = &xxv_design->xxv_ports[port_index];
        sfp_management_registers_t *const management_regs = &port_management_regs[port_index];

        management_regs->iic_regs = xxv_port->sfp_iic_regs;
        management_regs->gpio_input = xxv_port->sfp_gpio_input;
        management_regs->gpio_output = NULL;
        transfer_status = iic_initialise_controller (&management_regs->iic_controller, management_regs->iic_regs);
        if (transfer_status != IIC_TRANSFER_STATUS_SUCCESS)
        {
            printf ("IIC controller initialisation failed\n");
            exit (EXIT_FAILURE);
        }
    }

    display_menu = true;
    do
    {
        exit_requested = false;

        if (display_menu)
        {
            printf ("Menu:\n");
            printf ("0: Display module information\n");
            printf ("1: Display SFP discrete inputs\n");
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
                for (port_index = 0; port_index < xxv_design->num_xxv_ports; port_index++)
                {
                    printf ("Port %u\n", port_index);
                    display_module_information (&port_management_regs[port_index]);
                }
                break;

            case 1:
                /* Display the SFP discrete inputs */
                for (port_index = 0; port_index < xxv_design->num_xxv_ports; port_index++)
                {
                    sfp_gpio_inputs[port_index] = read_reg32 (port_management_regs[port_index].gpio_input, 0);
                }
                printf ("            ");
                for (port_index = 0; port_index < xxv_design->num_xxv_ports; port_index++)
                {
                    printf ("  Port  %u", port_index);
                }
                printf ("\n");
                for (uint32_t input_index = 0; input_index < VFIO_NELEMENTS (sfp_discrete_inputs); input_index++)
                {
                    printf ("%s", sfp_discrete_inputs[input_index].name);
                    for (port_index = 0; port_index < xxv_design->num_xxv_ports; port_index++)
                    {
                        printf ("    %u    ",
                                vfio_extract_field_u32 (sfp_gpio_inputs[port_index], sfp_discrete_inputs[input_index].bit_mask));
                    }
                    printf ("\n");
                }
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
    fpga_designs_t designs;

    read_command_line_arguments (argc, argv);

    /* Open the FPGA designs which have an IOMMU group assigned */
    identify_pcie_fpga_designs (&designs);

    /* Obtain the XVV design to be used for the test */
    uint32_t num_designs_with_xxvs = 0;
    fpga_design_t *xxv_design = NULL;
    for (uint32_t design_index = 0; design_index < designs.num_identified_designs; design_index++)
    {
        fpga_design_t *const candidate_design = &designs.designs[design_index];

        if (candidate_design->num_xxv_ports > 0)
        {
            num_designs_with_xxvs++;
            if (xxv_design == NULL)
            {
                xxv_design = candidate_design;
            }
        }
    }

    if (num_designs_with_xxvs == 0)
    {
        printf ("Error: Found no design with a supported XXV\n");
        exit (EXIT_FAILURE);
    }
    else if (num_designs_with_xxvs > 1)
    {
        printf ("Error: Found %u designs with XXV. Use -i option to select a single design\n", num_designs_with_xxvs);
        exit (EXIT_FAILURE);
    }
    else
    {
        sfp_management_menu (xxv_design);
    }

    close_pcie_fpga_designs (&designs);
}
