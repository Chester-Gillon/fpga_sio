/*
 * @file sfp_management_registers.h
 * @date 17 Dec 2026
 * @author Chester Gillon
 * @brief Defines an interface to read and display SFP management registers
 */

#ifndef SFP_MANAGEMENT_REGISTERS_H_
#define SFP_MANAGEMENT_REGISTERS_H_

#include "xilinx_axi_iic_transfers.h"


/* Contains the registers mapped for management of the SFP ports */
typedef struct
{
    /* When non-NULL used to read the inputs signal and the current state of the output signals (if output signals implemented) */
    const uint8_t *gpio_input;
    /* When non-NULL write only for the output signals */
    uint8_t *gpio_output;
    /* The mapped registers for the Xilinx IIC */
    uint8_t *iic_regs;
    /* The controller for I2C transfers */
    iic_controller_context_t iic_controller;
} sfp_management_registers_t;


void display_module_information (sfp_management_registers_t *const management_regs);

#endif /* SFP_MANAGEMENT_REGISTERS_H_ */
