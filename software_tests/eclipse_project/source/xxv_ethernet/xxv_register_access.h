/*
 * @file xxv_register_access.h
 * @date 17 Dec 2026
 * @author Chester Gillon
 * @brief Provides functions to access the XXV 10G/25G Ethernet Subsystem Configuration registers, Status registers, and Statistics counters.
 */

#ifndef XXV_REGISTER_ACCESS_H_
#define XXV_REGISTER_ACCESS_H_

#include "identify_pcie_fpga_design.h"
#include "ethernet_fcs.h"


/* The statistics counters maintained by the XXV for one port. */
typedef enum
{
    XXV_STAT_CYCLE_COUNT,
    XXV_STAT_RX_FRAMING_ERR,
    XXV_STAT_RX_BAD_CODE,
    XXV_STAT_RX_ERROR,

    XXV_STAT_ARRAY_SIZE
} xxv_statistic_counters_t;


/* Defines the value at which the XXV statistics counters saturate, based upon then having 48 bits.
 * The "Status and Statistics Register Space" section in PG210 says the counters saturate to 1s. */
#define XXV_STAT_NUM_BITS 48u
#define XXV_STAT_SATURATED_VALUE ((1ULL << XXV_STAT_NUM_BITS) - 1ULL)


/* Defines one statistic counter */
typedef struct
{
    /* Offsets for the LSB and MSB counter registers, from the base of the XXV registers. */
    uint32_t lsb_offset;
    uint32_t msb_offset;
    /* The display name used for the statistics counter */
    const char *name;
} xxv_statistics_counter_definition_t;


/* The statistics for one XXV port */
typedef struct
{
    /* Which design contains the XXV */
    fpga_design_t *design;
    /* Which XXV port the statistics are for */
    uint32_t port_num;
    /* The duration is nanoseconds over which the statistics are for.
     * Updated according to the interval between calls to xxv_snapshot_port_statistics() for each port.
     * This is based upon the time which which the tick mechanism is used to snapshot the counter values. */
    int64_t sample_duration_ns;
    /* Set when sample_duration_ns is valid, which will be after the 2nd and subsequent call to xxv_snapshot_port_statistics()
     * for a given port. */
    bool sample_duration_valid;
    /* The counter values read from the XXV statistic registers. */
    uint64_t counter_values[XXV_STAT_ARRAY_SIZE];
    /* The time at which the statistics were sampled by xxv_snapshot_port_statistics() */
    int64_t this_sample_tick_time_ns;
} xxv_port_statistics_t;


/* Specifies an iterator for operating on XXV ports.
 * No device filter, since can be handled via vfio_add_pci_device_location_filter() */
typedef struct
{
    /* The opened FPGA designs */
    fpga_designs_t *designs;
    /* Current design index for the iterator */
    uint32_t current_design_index;
    /* Current port on current_design_index for the iterator */
    uint32_t current_port_index;
    /* Optional filter for only a single port */
    uint32_t port_num_filter;
    bool port_num_filter_specified;
} xxv_port_iterator_t;


/* Controls if software is used to perform Ethernet FCS calculations, depending upon how the XXV is configured.
 * In normal use:
 * a. The XXV inserts the FCS on transmission.
 * b. The XXV deletes the FCS from received frames.
 *
 * This structure is used to allow testing of software performing FCS calculations, enabled according to the XXV configuration. */
typedef struct
{
    /* When true software inserts the transmitted FCS */
    bool insert_tx_fcs;
    /* When true the software verifies the received FCS */
    bool verify_rx_fcs;
    /* The context for calculating the FCS */
    ethernet_fcs_context_t fcs_context;
} xxv_software_fcs_t;


extern const xxv_statistics_counter_definition_t xxv_statistics_counter_definitions[XXV_STAT_ARRAY_SIZE];


void display_xxv_ports (const fpga_design_t *const design);
void xxv_snapshot_port_statistics (fpga_design_t *const design, const uint32_t port_num, xxv_port_statistics_t *const stats);
void xxv_read_port_statistics (xxv_port_statistics_t *const stats);
void xxv_display_port_statistics (const xxv_port_statistics_t *const stats);
void xxv_port_iterator_initialise (xxv_port_iterator_t *const iterator, fpga_designs_t *const designs,
                                   const uint32_t port_num_filter, const bool port_num_filter_specified);
fpga_design_t *xxv_port_iterator_next (xxv_port_iterator_t *const iterator, uint32_t *const port_num);
void xxv_reset_port (fpga_design_t *const design, const uint32_t port_num);
void xxv_software_fcs_initialise (xxv_software_fcs_t *const software_fcs,
                                  const xxv_port_definition_t *const xxv_tx_port, const xxv_port_definition_t *const xxv_rx_port);
bool xxv_software_fcs_verify (xxv_software_fcs_t *const software_fcs, const void *const rx_frame, size_t *const transfer_len,
                              uint32_t *const expected_fcs, uint32_t *const actual_fcs);
size_t xxv_software_fcs_get_tx_transfer_len (const xxv_software_fcs_t *const software_fcs, const size_t packet_len_excluding_fcs);
void xxv_software_fcs_insert (xxv_software_fcs_t *const software_fcs, void *const tx_frame, const size_t packet_len_excluding_fcs);


#endif /* XXV_REGISTER_ACCESS_H_ */
