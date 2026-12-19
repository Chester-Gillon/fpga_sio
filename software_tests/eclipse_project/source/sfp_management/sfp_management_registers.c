/*
 * @file sfp_management_registers.c
 * @date 17 Dec 2026
 * @author Chester Gillon
 * @brief Implements a library to read and display SFP management registers
 * @details
 *   This only implements functions for SFP I2C register accesses, which are common across multiple boards.
 *   While sfp_management_registers_t has GPIO fields for SFP discrete signals, the functions in this library don't manipulate
 *   the discrete signals as vary from board-to-board.
 */

#include "sfp_management_registers.h"
#include "vfio_bitops.h"

#include <math.h>
#include <stdio.h>

#include <linux/ethtool.h>


/**
 * @brief Perform a single I2C read from a SFP module
 * @details
 *  This attempts to work-around a race condition in iic_read(). If num_bytes==1 will actually read 2 bytes in a I2C transaction,
 *  and only return the 1st byte to the caller.
 * @param[in,out] management_regs Which SFP port to read from
 * @param[in] i2c_slave_address The module I2C address to read from
 * @param[in] data_address The start address to read data from from
 * @param[in] num_bytes The number of data bytes to read
 * @param[out] data_read The data read from I2C, using a single transaction.
 * @return Returns IIC_TRANSFER_STATUS_SUCCESS if the read was successful
 */
static iic_transfer_status_t sfp_i2c_single_read (sfp_management_registers_t *const management_regs, const uint8_t i2c_slave_address,
                                                  const uint8_t data_address, size_t num_bytes, uint8_t data[const num_bytes])
{
    iic_transfer_status_t status;

    status = iic_write (&management_regs->iic_controller, i2c_slave_address, sizeof (data_address), &data_address,
            IIC_TRANSFER_OPTION_REPEATED_START);

    if (status == IIC_TRANSFER_STATUS_SUCCESS)
    {
        if (num_bytes == 1)
        {
            uint8_t read_buffer[2];

            /* Attempt to work-around the race condition in iic_read() which may get stuck when attempt to read a single byte.
             * This reads 2 bytes, and copies only the 1st into the callers buffer. */
            status = iic_read (&management_regs->iic_controller, i2c_slave_address, sizeof (read_buffer), read_buffer, IIC_TRANSFER_OPTION_STOP);
            data[0] = read_buffer[0];
        }
        else
        {
            status = iic_read (&management_regs->iic_controller, i2c_slave_address, num_bytes, data, IIC_TRANSFER_OPTION_STOP);
        }
    }

    return status;
}


/**
 * @brief Perform an I2C read from a SFP module
 * @details
 *  The data_reverse_read is for verifying that the I2C operation can perform addressing as expected.
 *  For data items which are constant, data_single_read and data_reverse_read should have the same values.
 * @param[in,out] management_regs Which SFP port to read from
 * @param[in] i2c_slave_address The module I2C address to read from
 * @param[in] data_address The start address to read data from from
 * @param[in] num_bytes The number of data bytes to read
 * @param[out] data_single_read The data read from I2C, using a single transaction.
 * @param[out] data_reverse_read When non-NULL the data read from I2C, using multiple transactions which work backwards
 *                               with a decrementing data address for every transaction.
 * @return Returns IIC_TRANSFER_STATUS_SUCCESS if the read was successful
 */
static iic_transfer_status_t sfp_module_read (sfp_management_registers_t *const management_regs, const uint8_t i2c_slave_address,
                                              const uint8_t data_address, size_t num_bytes,
                                              uint8_t data_single_read[const num_bytes],
                                              uint8_t data_reverse_read[const num_bytes])
{
    iic_transfer_status_t status;

    /* Always perform a single read transaction */
    status = sfp_i2c_single_read (management_regs, i2c_slave_address, data_address, num_bytes, data_single_read);

    /* Perform a reverse read when requested */
    if (data_reverse_read != NULL)
    {
        uint8_t chunk_data_address = (uint8_t) (data_address + num_bytes);
        size_t bytes_remaining = num_bytes;

        while ((status == IIC_TRANSFER_STATUS_SUCCESS) && (bytes_remaining > 0))
        {
            /* Due to the work-around applied in qsfp_i2c_single_read() read chunks of 2 bytes in reverse */
            const size_t bytes_in_chunk = (bytes_remaining > 1) ? 2 : 1;

            chunk_data_address -= (uint8_t) bytes_in_chunk;
            bytes_remaining -= bytes_in_chunk;
            status = sfp_i2c_single_read (management_regs, i2c_slave_address, chunk_data_address, bytes_in_chunk,
                    &data_reverse_read[bytes_remaining]);
        }
    }

    return status;
}


/**
 * @brief Verify a check code for fields in a SFF module
 * @param[in] num_bytes_checked The number of bytes in the check code.
 * @param[in] data The bytes covered by the check code.
 * @param[in] expected_sum The expected sum of the bytes in the check code.
 */
static bool verify_sff_check_code (const uint32_t num_bytes_checked, const uint8_t data[const num_bytes_checked],
                                   const uint8_t expected_sum)
{
    uint8_t actual_sum = 0;

    for (uint32_t byte_index = 0; byte_index < num_bytes_checked; byte_index++)
    {
        actual_sum += data[byte_index];
    }

    return actual_sum == expected_sum;
}


/**
 * @brief Display SFP module information
 * @details
 *  Displays a sample of values defined by "SFF-8472 Specification for Management Interface for SFP+".
 *  As a way of validating the I2C communication, reads the lower page with the identification in both directions
 *  and verifies the SFF check code for both read directions.
 * @param[in,out] management_regs Which SFP port to read from
 */
void display_module_information (sfp_management_registers_t *const management_regs)
{
    uint8_t data_forward[ETH_MODULE_SFF_8079_LEN];
    uint8_t data_reverse[ETH_MODULE_SFF_8079_LEN];
    iic_transfer_status_t status;

    status = sfp_module_read (management_regs, 0x50, 0, sizeof (data_forward), data_forward, data_reverse);
    if (status == IIC_TRANSFER_STATUS_SUCCESS)
    {
        if (!verify_sff_check_code (63, &data_forward[0], data_forward[63]))
        {
            printf ("Base ID forward check code failed\n");
        }
        else if (!verify_sff_check_code (31, &data_forward[64], data_forward[95]))
        {
            printf ("Extended ID forward check code failed\n");
        }
        if (!verify_sff_check_code (63, &data_reverse[0], data_reverse[63]))
        {
            printf ("Base ID reverse check code failed\n");
        }
        else if (!verify_sff_check_code (31, &data_reverse[64], data_reverse[95]))
        {
            printf ("Extended ID reverse check code failed\n");
        }
        else
        {
            printf ("Module identifier = 0x%02x\n", data_forward[0]);

            const int vendor_name_start = 20;
            const int vendor_name_len = 16;
            printf ("Vendor Name = \"%.*s\"\n",
                    vendor_name_len, &data_forward[vendor_name_start]);

            const int vendor_pn_start = 40;
            const int vendor_pn_len = 16;
            printf ("Vendor PN = \"%.*s\"\n",
                    vendor_pn_len, &data_forward[vendor_pn_start]);

            const int vendor_rev_start = 56;
            const int vendor_rev_len = 4;
            printf ("Vendor rev = \"%.*s\"\n",
                    vendor_rev_len, &data_forward[vendor_rev_start]);

            const int vendor_sn_start = 68;
            const int vendor_sn_len = 16;
            printf ("Vendor SN = \"%.*s\"\n",
                    vendor_sn_len, &data_forward[vendor_sn_start]);

            /* If implemented, display the digital diagnostic monitoring defined by SFF-8472 */
            const uint32_t diagnostic_monitoring_type = data_forward[92];
            const bool digital_diagnostic_monitoring_implemented = (diagnostic_monitoring_type & VFIO_BIT (6)) != 0;
            const bool internally_calibrated = (diagnostic_monitoring_type & VFIO_BIT (5)) != 0;
            const bool average_receive_power = (diagnostic_monitoring_type & VFIO_BIT (3)) != 0;
            const bool address_change_required = (diagnostic_monitoring_type & VFIO_BIT (2)) != 0;

            if (digital_diagnostic_monitoring_implemented)
            {
                if (address_change_required)
                {
                    printf ("Address change required for digital diagnostic monitoring - no support in this program\n");
                }
                else if (internally_calibrated)
                {
                    uint8_t digital_diagnostic_monitoring[128];

                    status = sfp_module_read (management_regs, 0x51, 0,
                            sizeof (digital_diagnostic_monitoring), digital_diagnostic_monitoring, NULL);
                    if (status == IIC_TRANSFER_STATUS_SUCCESS)
                    {
                        /* Units of power are 0.1 micro Watts */
                        const uint32_t tx_power_int = (digital_diagnostic_monitoring[102] * 256u) + digital_diagnostic_monitoring[103];
                        const uint32_t rx_power_int = (digital_diagnostic_monitoring[104] * 256u) + digital_diagnostic_monitoring[105];
                        const double tx_power_mw = (double) tx_power_int / 1E4;
                        const double rx_power_mw = (double) rx_power_int / 1E4;
                        const double tx_power_dbm = 10 * log10 (tx_power_mw);
                        const double rx_power_dbm = 10 * log10 (rx_power_mw);

                        printf ("Measured TX output power: %6.4f mW / %6.2f dBm\n", tx_power_mw, tx_power_dbm);
                        printf ("Measured RX input power: %6.4f mW / %6.2f dBm (%s)\n", rx_power_mw, rx_power_dbm,
                                average_receive_power ? "average receiver power" : "Optical modulation amplitude");

                        /* Temperature is 16 bit twos-complement, with least significant bit representing 1/256 Celsius */
                        const int16_t temperature_int =
                                (int16_t) ((digital_diagnostic_monitoring[96] * 256u) + digital_diagnostic_monitoring[97]);
                        const double temperature_celsuis = (double) temperature_int / 256.0;
                        printf ("Temperature: %.3f °C\n", temperature_celsuis);

                        /* Units of supply voltage are 100 microvolts */
                        const uint32_t vcc_int = (digital_diagnostic_monitoring[98] * 256u) + digital_diagnostic_monitoring[99];
                        const double vcc_volts = (double) vcc_int / 1E4;
                        printf ("Vcc: %.4f V\n", vcc_volts);

                        /* Units of TX bias current are 2uA */
                        const uint32_t tx_bias_current_int =
                                (digital_diagnostic_monitoring[100] * 256u) + digital_diagnostic_monitoring[101];
                        const double tx_bias_current_milliamps = (double) tx_bias_current_int / 500.0;
                        printf ("TX bias current: %.3f mA\n", tx_bias_current_milliamps);
                    }
                    else
                    {
                        printf ("Failed to read digital diagnostic monitoring (%s)\n", iic_transfer_status_names[status]);
                    }
                }
                else
                {
                    printf ("This program only supported internally calibrated digital diagnostic monitoring\n");
                }
            }
            else
            {
                printf ("Digital diagnostic monitoring not implemented\n");
            }
        }
    }
    else
    {
        printf ("Failed to read module (%s)\n", iic_transfer_status_names[status]);
    }
}

