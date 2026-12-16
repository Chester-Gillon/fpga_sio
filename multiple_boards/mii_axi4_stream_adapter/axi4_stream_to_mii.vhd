----------------------------------------------------------------------------------
-- Company: 
-- Engineer: Chester Gillon
-- 
-- Create Date: 12/05/2026 10:09:13 AM
-- Design Name: 
-- Module Name: axi4_stream_to_mii - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
--   Written for use with the 10G/25G Ethernet Subsystem in PCS/PMA mode as a simple way to receive the payload of an
--   Ethernet frame on a AXI4 stream and transmit an Ethernet frame on the MII interface. 
--   I.e. to act as the receive part of a basic MAC.
--
--   Limitations are:
--   1. Doesn't calculate the FCS of the Ethernet frame. The FCS must already be present as part of the payload
--      received from the AXI4 stream.
--   2. While the generic TDATA_NUM_BYTES supports use with 32 or 64 bit MII data widths,
--      has only been tested with a 32-bit MII data width. The reasons are:
--      a. The mii_to_axi4_stream doesn't yet support a 64-bit MII data width.
--      b. To be able to test the mii_to_axi4_stream with a 64-bit MII data width, this
--         code would need a way of allowing an Ethernet frame to start in MII lane 4 as well as lane 0.
--         That would involve changing the logic for sending the IPG to send idles in MII lanes 0-3 only
--         to be able to start the next frame in MII lane 4.   
--   3. Has no way of indicating a transmit underrun to the user.
--   4. No implementation of a Deficit Idle Counter (DIC), so won't achieve the maximum bandwidth.
--      See https://adaptivesupport.amd.com/s/question/0D52E00006hpKiCSAU
--   5. No implementation for sending local or remote fault indications.
--   6. No detection of attempting to send under or oversize packets.
--      This allows sending invalid frames for testing purposes.
--
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
--   1. Is written to only use VHDL-2002 to allow use as a module in a Vivado block diagram.
--      As of Vivado 2025.2 a VHDL-2008 module can't be used as the top-level module to
--      be inserted into a block diagram.
--   2. Has some types, constants, fuctions and procedures for MII helpers which are duplicates
--      of those in axi4_stream_to_mii. Originally tried to use a VHDL-2008 generic package mii_symbols
--      which instantiated with the following in the axi4_stream_to_mii architecture:
--        package mii is new work.mii_symbols generic map (TDATA_NUM_BYTES => TDATA_NUM_BYTES);
--
--      Which was supported for synthesis. However, behavioral simulation failed with:
--        [XSIM 43-4187] The "Vhdl 2008 Package Instantiation Declaration in Architecture Body" is not supported yet for simulation.
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity axi4_stream_to_mii is
    generic (TDATA_NUM_BYTES : integer);
    Port ( s_axi_aclk : in STD_LOGIC;
           s_tdata : in STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
           s_tlast : in STD_LOGIC;
           s_tready : out STD_LOGIC;
           s_tvalid : in STD_LOGIC;
           s_tkeep : in STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0);
           nreset : in STD_LOGIC;
           tx_mii_d : out STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
           tx_mii_c : out STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0));
end axi4_stream_to_mii;

architecture Behavioral of axi4_stream_to_mii is
    -- Declare attributes for clocks and reset. See UG994
    ATTRIBUTE X_INTERFACE_INFO : STRING;
    ATTRIBUTE X_INTERFACE_INFO of s_axi_aclk: SIGNAL is "xilinx.com:signal:clock:1.0 s_axi_aclk CLK";
    ATTRIBUTE X_INTERFACE_PARAMETER : STRING;
    ATTRIBUTE X_INTERFACE_PARAMETER of s_axi_aclk: SIGNAL is "ASSOCIATED_BUSIF s";
    
    attribute X_INTERFACE_INFO of nreset : signal is "xilinx.com:signal:reset:1.0 rst RST";
    attribute X_INTERFACE_PARAMETER of nreset : signal is "POLARITY ACTIVE_LOW";

    subtype byte_type is STD_LOGIC_VECTOR (7 downto 0);
    subtype bit_vector_type is STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0); 
    type byte_vector_type is array (TDATA_NUM_BYTES - 1 downto 0) of byte_type;
    subtype control_vector_type is STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0);

    -- Control symbols
    constant mii_idle      : byte_type := x"07";
    constant mii_start     : byte_type := x"FB";
    constant mii_terminate : byte_type := x"FD";

    -- Data symbols
    constant mii_preamble  : byte_type := x"55";
    constant mii_SFD       : byte_type := x"D5"; -- Start Frame Delimiter

    -- Get one byte from bit vector
    function get_byte (data : in bit_vector_type; index : in integer) return byte_type is
    begin
        return data (((index + 1) * 8) - 1 downto index * 8);
    end get_byte;
    
    -- Set one data byte in the MII output.
    procedure update_data_byte (data    : inout bit_vector_type;
                                control : inout control_vector_type;
                                index   : in integer;
                                value   : in byte_type) is
    begin
        data (((index + 1) * 8) - 1 downto index * 8) := value;
        control (index) := '0';
    end update_data_byte;           
    
    -- Set one control byte in the MII output.
    procedure update_control_byte (data    : inout bit_vector_type;
                                   control : inout control_vector_type;
                                   index   : in integer;
                                   value   : in byte_type) is
    begin
        data (((index + 1) * 8) - 1 downto index * 8) := value;
        control (index) := '1';
    end update_control_byte;           
    
    signal ipg_num_idles_sent : unsigned (4 downto 0);
    
    -- Minimum Ethernet interpacket gap
    constant ipg_min_bytes : unsigned := to_unsigned (12, ipg_num_idles_sent'length);
    
    -- The state for generating an Ethernet frame, using the bytes read from the AXI stream
    type tx_state_type is 
        (reset_asserted,
         awaiting_start,
         complete_start,
         transmitting_data,
         transmit_terminate,
         transmit_ipg,
         flushing_underrun);

    signal tx_state : tx_state_type;
    
begin
    -- Check the width is one supported by the 10G/25G Ethernet Subsystem.
    -- This allows assumptions about minimum widths in the states.
    --
    -- @todo When this is compiled OOC by Vivado the -assert option set in the project doesn't
    -- get flowed down the OOC synthesis.
    --
    -- The following can be used to set the -assert option on the OOC synthesis: 
    --   set_property STEPS.SYNTH_DESIGN.ARGS.ASSERT 1 [get_runs *synth_1]
    --
    -- However, as per https://adaptivesupport.amd.com/s/question/0D54U00008JM5dHSAT/stepssynthdesignargsassert-for-ooc-synthesis?language=en_US
    -- this doesn't get saved by write_project_tcl.
    assert TDATA_NUM_BYTES = 4 or TDATA_NUM_BYTES = 8
        report "Unsupported TDATA_NUM_BYTES" severity failure;

    process (s_axi_aclk)
        variable num_available_input_bytes : integer;
        variable tx_mii_d_int : STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
        variable tx_mii_c_int : STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0);
    begin
        if (s_axi_aclk'EVENT and s_axi_aclk = '1') then
            if nreset = '0' then
                -- Reset, during which transmit all idles on mii and indicate the AXI4 stream isn't ready
                tx_state <= reset_asserted;
                for i in byte_vector_type'range loop
                    update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                        index => i, value => mii_idle);
                end loop;
                s_tready <= '0';
            else
                case tx_state is
                    when reset_asserted =>
                        -- While reset is asserted transmit idle symbols on Ethernet and indicate
                        -- not ready for data.
                        s_tready <= '0';
                        for i in byte_vector_type'range loop
                            update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                index => i, value => mii_idle);
                        end loop;
                        
                        if nreset = '1' then
                            -- Reset is no longer asserted.
                            tx_state <= awaiting_start;
                        end if;
                        
                    when awaiting_start =>
                        -- Indicate not ready until have transmitted Ethernet frame start
                        s_tready <= '0';
                        
                        if s_tvalid = '1' then
                            -- Have seen the first beat of a AXI4 stream packet
                            if TDATA_NUM_BYTES = 8 then
                                -- With a 8 byte width, can transmit the complete Ethernet frame start of
                                -- start, 6 preambles and SFD in one cycle. 
                                update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                    index => 0, value => mii_start);
                                for i in 6 downto 1 loop
                                    update_data_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                        index => i, value => mii_preamble);
                                end loop;
                                update_data_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                     index => 7, value => mii_SFD);
                                
                                -- Ethernet frame start complete, so move on transmitting data
                                tx_state <= transmitting_data;
                            else
                                -- With a 4 byte width, transmit first half of Ethernet frame start of
                                -- start and 3 preambles. 
                                update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                    index => 0, value => mii_start);
                                for i in 3 downto 1 loop
                                    update_data_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                        index => i, value => mii_preamble);
                                end loop;
                                
                                -- Move on to completing the Ethernet frame start
                                tx_state <= complete_start;
                            end if;
                        end if;
                        
                    when complete_start =>
                        -- With a 4 byte width, transmit second half of Ethernet frame start of
                        -- 3 preambles and SFD.
                        for i in 2 downto 0 loop
                            update_data_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                index => i, value => mii_preamble);
                        end loop;
                        update_data_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                            index => 3, value => mii_SFD);

                        -- Ethernet frame start complete, so move on transmitting data
                        ipg_num_idles_sent <= to_unsigned (0, ipg_num_idles_sent'length);
                        tx_state <= transmitting_data;

                        -- Are ready for more input data
                        s_tready <= '1';
                        
                    when transmitting_data =>
                        if s_tvalid = '1' then
                            if s_tlast = '1' then
                                -- The last beat of the AXI4 stream packet. Need to handle partial data.
                                if s_tkeep (TDATA_NUM_BYTES - 1) = '1' then
                                    -- Last beat was complete width.
                                    -- Transmit full width data
                                    for i in byte_vector_type'range loop
                                        update_data_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                            index => i,
                                            value => get_byte (data => s_tdata, index => i));
                                    end loop;

                                    -- Move on to termimate the Ethernet frame                                
                                    s_tready <= '0';
                                    tx_state <= transmit_terminate;
                                else
                                    -- Find the number of input bytes in the final beat
                                    num_available_input_bytes := 0;
                                    for i in 1 to TDATA_NUM_BYTES - 1 loop
                                        if s_tkeep (i - 1) = '1' and s_tkeep (i) = '0' then
                                            num_available_input_bytes := i;
                                            exit;
                                        end if;
                                    end loop; 

                                    for i in 0 to TDATA_NUM_BYTES - 1 loop
                                        if i < num_available_input_bytes then
                                            -- Transmit input byte on mii lane
                                            update_data_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                                index => i,
                                                value => get_byte (data => s_tdata, index => i));
                                        elsif i = num_available_input_bytes then
                                            -- Transmit terminate on mii lane
                                            update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                                index => i, value => mii_terminate);
                                        else
                                            -- Transmit idle on mii lane
                                            update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                                index => i, value => mii_idle);
                                            ipg_num_idles_sent <= ipg_num_idles_sent + 1;
                                        end if;
                                    end loop;
                                
                                    -- Not ready for the next AXI4 stream packet while complete transmitting Ethernet frame
                                    tx_state <= transmit_ipg;
                                    s_tready <= '0';
                                end if;
                            else
                                -- Transmit full width data
                                for i in byte_vector_type'range loop
                                    update_data_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                        index => i,
                                        value => get_byte (data => s_tdata, index => i));
                                end loop;
                            end if;
                        else
                            -- tvalid being de-asserted is an error condition due to a transmit
                            -- underrun. Abort the frame being transmitted.
                            -- Should cause a bad FCS to be detected by the receiver.
                            update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                index => 0, value => mii_terminate);
                            for i in TDATA_NUM_BYTES - 1 downto 1 loop
                                update_data_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                    index => i, value => mii_idle);
                            end loop;
                            tx_state <= flushing_underrun;
                        end if;
                        
                    when transmit_terminate =>
                        -- Transmit the a Ethernet packet terminate in mii lane 0,
                        -- and idles in the other lanes.
                        update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                            index => 0, value => mii_terminate);
                        for i in TDATA_NUM_BYTES - 1 downto 1 loop
                            update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                index => i, value => mii_idle);
                        end loop;
                        ipg_num_idles_sent <= to_unsigned (TDATA_NUM_BYTES - 1, ipg_num_idles_sent'length);
                        tx_state <= transmit_ipg;
                        s_tready <= '0';
                         
                    when transmit_ipg =>
                        -- Send idles in all mii lanes
                        for i in byte_vector_type'range loop
                            update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                index => i, value => mii_idle);
                        end loop;
                         
                        if (ipg_num_idles_sent + to_unsigned (TDATA_NUM_BYTES, ipg_num_idles_sent'length)) >= ipg_min_bytes then
                            -- Have sent at least the minimum number of idles for the IPG, 
                            -- so ready for the next AXI4 stream packet.
                            tx_state <= awaiting_start;
                            s_tready <= '0';
                        else
                            -- Need to send some more idles for the IPG.
                            s_tready <= '0';
                        end if;
                         
                        -- Add the idle bytes which are sent in beat
                        ipg_num_idles_sent <= ipg_num_idles_sent + to_unsigned (TDATA_NUM_BYTES, ipg_num_idles_sent'length);

                    when flushing_underrun =>
                        -- Following detecting a transmit underrun, transmit idles while waiting
                        -- for the end of the AXI4 stream packet.
                        s_tready <= '1';
                        for i in byte_vector_type'range loop
                            update_control_byte (data => tx_mii_d_int, control => tx_mii_c_int,
                                index => i, value => mii_idle);
                        end loop;
                        if s_tvalid = '1' and s_tlast = '1' then
                            -- Have seen end of AXI4 stream packet
                            tx_state <= awaiting_start;
                            s_tready <= '0';
                        end if;
                        
                    when others =>
                        -- Illegal state, so reset
                        tx_state <= reset_asserted;
                        s_tready <= '0';
                end case;
            end if;
        end if;

        -- tx_mii_d_int and tx_mii_c_int are variables to allow the update_data_byte and update_control_byte
        -- procedures to update one byte at a time in VHDL-2002.
        -- Assign these internal variables to the output signals. 
        tx_mii_d <= tx_mii_d_int;
        tx_mii_c <= tx_mii_c_int;
        
    end process;   
   
end Behavioral;
