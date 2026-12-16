----------------------------------------------------------------------------------
-- Company: 
-- Engineer: Chester Gillon
-- 
-- Create Date: 12/12/2026 07:01:36 PM
-- Design Name: 
-- Module Name: mii_to_axi4_stream - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
--   Written for use with the 10G/25G Ethernet Subsystem in PCS/PMA mode as a simple way to extract the payload for a
--   received Ethernet frame from the the MII and output the payload as an AXI4 stream packet. 
--   I.e. to act as the receive part of a basic MAC.
--
--   Limitations are:
--   1. Only supports a 32-bit MII data width. To support a 64-bit MII data width would need to add logic to detect
--      a start in either MII lane 0 or 4, and shuffle the output data into 64-bit boundaries.
--   2. Doesn't check or remove the FCS. The FCS is just output as data to be checked by the comsumer of the
--      the AXI4 stream packets.
--   3. Doesn't monitor the AXI4 stream s_tready and no way of reporting dropped data due to the other end
--      of the AXI4 stream not being ready for data.
--   4. No implementation for detecting received local or remote fault indications. They will just be discarded
--      while looking for the next Ethernet frame start.
--   5. No way to indicate Ethernet frames which end with an error condition. The end of the frame payload
--      is detected by any control symbol, rather than just the terminate symbol.
--   6. No detection of under or oversize Ethernet frames. Left to the consumer of the AXI4 stream packets. 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
--   Same as axi4_stream_to_mii
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity mii_to_axi4_stream is
    generic (TDATA_NUM_BYTES : integer);
    Port ( m_axi_aclk : in STD_LOGIC;
           m_tdata : out STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
           m_tlast : out STD_LOGIC;
           m_tvalid : out STD_LOGIC;
           m_tkeep : out STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0);
           nreset : in STD_LOGIC;
           rx_mii_d : in STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
           rx_mii_c : in STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0));
end mii_to_axi4_stream;

architecture Behavioral of mii_to_axi4_stream is

    -- Declare attributes for clocks and reset. See UG994
    ATTRIBUTE X_INTERFACE_INFO : STRING;
    ATTRIBUTE X_INTERFACE_INFO of m_axi_aclk: SIGNAL is "xilinx.com:signal:clock:1.0 m_axi_aclk CLK";
    ATTRIBUTE X_INTERFACE_PARAMETER : STRING;
    ATTRIBUTE X_INTERFACE_PARAMETER of m_axi_aclk: SIGNAL is "ASSOCIATED_BUSIF m";
    
    attribute X_INTERFACE_INFO of nreset : signal is "xilinx.com:signal:reset:1.0 rst RST";
    attribute X_INTERFACE_PARAMETER of nreset : signal is "POLARITY ACTIVE_LOW";

    subtype byte_type is STD_LOGIC_VECTOR (7 downto 0);
    subtype bit_vector_type is STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0); 
    subtype control_vector_type is STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0);

    -- Control symbols
    constant mii_start     : byte_type := x"FB";

    -- Data symbols
    constant mii_preamble  : byte_type := x"55";
    constant mii_SFD       : byte_type := x"D5"; -- Start Frame Delimiter
    
    -- The state for generating a AXI4 stream packet, using the contents of a received Ethernet frame
    type rx_state_type is
        (reset_asserted,
         awaiting_start,
         confirm_start,
         receive_active);

    signal rx_state : rx_state_type;

    constant mii_all_data : control_vector_type := (others => '0');

    -- Get one byte from bit vector
    function get_byte (data : in bit_vector_type; index : in integer) return byte_type is
    begin
        return data (((index + 1) * 8) - 1 downto index * 8);
    end get_byte;

    -- Check for a specific received MII data byte
    function match_data_byte (data    : in bit_vector_type;
                              control : in control_vector_type;
                              index   : in integer;
                              value   : in byte_type) return boolean is
    begin
        return control (index) = '0' and get_byte (data => data, index => index) = value;
    end match_data_byte;           

    -- Check for a specific received MII control byte
    function match_control_byte (data    : in bit_vector_type;
                                 control : in control_vector_type;
                                 index   : in integer;
                                 value   : in byte_type) return boolean is
    begin
        return control (index) = '1' and get_byte (data => data, index => index) = value;
    end match_control_byte;
    
    -- Indicates what has been received on the reveive MII, for the purpose of detecting
    -- Ethernet frame boundaries
    type rx_data_type is
        (rx_no_data,      -- No frame payload data bytes
         rx_terminate,    -- Terminate in MII lane 0
         rx_partial_data, -- Some payload data in initial MII lanes and then a terminate
         rx_full_data);   -- Payload data in all MII lanes

    -- Two stage pipeline to output the received paylpoad bytes as an AXI4 stream packet.
    -- Done to allow tlast to be set on the final beat of a 4 byte aligned payload, which only detect
    -- when receive a terminate in MII lane 0.
    signal current_tdata : STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
    signal current_tkeep : STD_LOGIC_VECTOR (TDATA_NUM_BYTES -1 downto 0);
    signal current_rx_data : rx_data_type;

    signal previous_tdata : STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
    signal previous_tkeep : STD_LOGIC_VECTOR (TDATA_NUM_BYTES -1 downto 0);
    signal previous_rx_data : rx_data_type;

begin
    -- Check the width is one supported by this module.
    assert TDATA_NUM_BYTES = 4
        report "Unsupported TDATA_NUM_BYTES" severity failure;

    process (m_axi_aclk)
        variable start_seen : boolean;
        variable num_available_input_bytes : integer;
    begin
        if (m_axi_aclk'EVENT and m_axi_aclk = '1') then
            if nreset = '0' then
                -- Reset, in which indicate no data
                rx_state <= reset_asserted;
                m_tlast <= '0';
                m_tvalid <= '0';
                current_rx_data <= rx_no_data;
                previous_rx_data <= rx_no_data;
            else
                num_available_input_bytes := 0;
                current_rx_data <= rx_no_data;
                case rx_state is
                    when reset_asserted =>
                        if nreset = '1' then
                            -- Reset is no longer asserted.
                            rx_state <= awaiting_start;
                        end if;
                        
                    when awaiting_start =>
                        -- Check for a partial start sequence in the mii lanes.
                        start_seen := match_control_byte (data => rx_mii_d, control => rx_mii_c,
                            index => 0, value => mii_start);
                        for i in 1 to TDATA_NUM_BYTES - 3 loop
                            start_seen := start_seen and
                                match_data_byte (data => rx_mii_d, control => rx_mii_c,
                                    index => i, value => mii_preamble);
                        end loop;

                        if start_seen then
                            -- A partial start has been seen.
                            rx_state <= confirm_start;
                        end if;                            
                        
                    when confirm_start =>
                        -- Check for completion of an Ethernet frame start in the first 4 mii lanes
                        start_seen := true;
                        for i in 0 to 2 loop
                            start_seen := start_seen and
                                match_data_byte (data => rx_mii_d, control => rx_mii_c,
                                    index => i, value => mii_preamble);
                        end loop;
                        start_seen := start_seen and
                            match_data_byte (data => rx_mii_d, control => rx_mii_c,
                                index => 3, value => mii_SFD);
                                
                        if start_seen then
                            -- A complete start has been seen, so move to receive active
                            rx_state <= receive_active;

                            -- No receive data yet available
                            current_tkeep <= (others => '0');
                        else
                            -- Failed to detect a complete start, so try again
                            rx_state <= awaiting_start;
                        end if;
                        
                    when receive_active =>
                        -- Find the number of available input bytes, stopping at the first control symbol.
                        -- This declares the end of an Ethernet frame on any control symbol, rather than specifically
                        -- looking for teminate. I.e. any error will also termimate the Ethernet frame.
                        -- This module doesn't have any way of reporting an error on a received Ethernet frame,
                        -- other than ending the AXI stream packet which should result in an invalid FCS
                        -- in the event of an Ethernet frame ending with an error control symbol.
                        current_tkeep <= (others => '0');
                        for i in 0 to TDATA_NUM_BYTES - 1 loop
                            if rx_mii_c (i) = '0' then
                                num_available_input_bytes := num_available_input_bytes + 1;
                                current_tkeep (i) <= '1';
                            else
                                exit;
                            end if;
                        end loop;
                    
                        current_tdata <= rx_mii_d;

                        if num_available_input_bytes = 0 then
                            -- Ethernet frame terminate with no data payload
                            current_rx_data <= rx_terminate;
                            rx_state <= awaiting_start;
                        elsif num_available_input_bytes < TDATA_NUM_BYTES then
                            -- Ethernet frame terminate with partial data payload
                            current_rx_data <= rx_partial_data;
                            rx_state <= awaiting_start;
                        else
                            -- Full data payload, so continue to receive
                            current_rx_data <= rx_full_data;
                        end if;
                        
                    when others =>
                        -- Illegal state, so reset
                        rx_state <= reset_asserted;
                end case;
                
                -- Set the AXI4 stream packet output.
                -- tdata and tkeep may change whe tvalid is inactive.
                -- Testing both current_rx_data and previous_rx_data handles that when the receive_active state sees
                -- a full beat of MII data, it doesn't know if the next MII data beat will have a terminate in MII lane 0.  
                m_tdata <= previous_tdata;
                m_tkeep <= previous_tkeep;
                if current_rx_data = rx_terminate then
                    -- AXI4 stream packet ends on a full beat.
                    -- Means saw a terminate in MII lane 0.
                    m_tvalid <= '1';
                    m_tlast <= '1';
                elsif previous_rx_data = rx_partial_data then 
                    -- AXI4 stream packet ends on a partial beat
                    -- Means saw a terminate in MII lane 1 or above.
                    m_tvalid <= '1';
                    m_tlast <= '1';
                elsif previous_rx_data = rx_full_data then
                    -- AXI4 stream has full data for this beat, which means mid packet
                    m_tvalid <= '1';
                    m_tlast <= '0';
                else
                    -- AXI4 stream has no data for this beat, which means no packet in progress
                    m_tvalid <= '0';
                    m_tlast <= '0';
                end if;

                -- Update pipeline of output data                
                previous_tdata <= current_tdata;
                previous_tkeep <= current_tkeep;
                previous_rx_data <= current_rx_data;
            end if;
        end if;
    end process;

end Behavioral;
