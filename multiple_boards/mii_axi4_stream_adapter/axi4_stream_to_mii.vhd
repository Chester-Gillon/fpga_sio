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
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

library WORK;
use WORK.mii_symbols;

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
    ATTRIBUTE X_INTERFACE_PARAMETER of s_axi_aclk: SIGNAL is "ASSOCIATED_BUSIF s:m";
    
    attribute X_INTERFACE_INFO of nreset : signal is "xilinx.com:signal:reset:1.0 rst RST";
    attribute X_INTERFACE_PARAMETER of nreset : signal is "POLARITY ACTIVE_LOW";
    
    package mii is new work.mii_symbols generic map (TDATA_NUM_BYTES => TDATA_NUM_BYTES);

    signal pending_byte : mii.byte_type;
    
    signal ipg_num_idles_sent : unsigned (4 downto 0);
    
    -- Minimum Ethernet interpacket gap
    constant ipg_min_bytes : unsigned := to_unsigned (12, ipg_num_idles_sent'length);
    
    -- The state for generating an Ethernet frame, using the bytes read from the AXI stream
    type tx_state_type is 
        (reset_asserted,
         awaiting_start,
         transmitting_data,
         transmit_terminate,
         transmit_final_byte,
         transmit_ipg,
         flushing_underrun);
    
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
        variable tx_state : tx_state_type;
        variable num_available_input_bytes : integer;
        variable tx_mii_d_int : STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
        variable tx_mii_c_int : STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0);
    begin
        if (s_axi_aclk'EVENT and s_axi_aclk = '1') then
            if nreset = '0' then
                -- Reset, during which transmit all idles on mii and indicate the AXI4 stream isn't ready
                tx_state := reset_asserted;
                for i in mii.byte_vector_type'range loop
                    mii.update_byte (data_vector => tx_mii_d_int, byte_index => i, byte_value => mii.idle);
                    tx_mii_c_int (i) := '1';
                end loop;
                s_tready <= '0';
            else
                case tx_state is
                    when reset_asserted =>
                        -- While reset is asserted transmit idle symbols on Ethernet and indicate
                        -- not ready for data.
                        s_tready <= '0';
                        for i in mii.byte_vector_type'range loop
                            mii.update_byte (data_vector => tx_mii_d_int, byte_index => i, byte_value => mii.idle);
                            tx_mii_c_int (i) := '1';
                        end loop;
                        
                        if nreset = '1' then
                            -- Reset is no longer asserted.
                            tx_state := awaiting_start;
                        end if;
                        
                     when awaiting_start =>
                        s_tready <= '1';
                        if s_tvalid = '1' then
                            -- Have seen the first beat of a AXI4 stream packet. Start transmitting an
                            -- Ethernet frame. The initial MII lane is the start, the others are the initial data
                            -- bytes shuffled by one. 
                            mii.update_byte (data_vector => tx_mii_d_int, byte_index => 0, byte_value => mii.start);
                            tx_mii_c_int (0) := '1';
                            for i in TDATA_NUM_BYTES - 1 downto 1 loop
                                mii.update_byte (data_vector => tx_mii_d_int, byte_index => i,
                                    byte_value => mii.get_byte (data_vector => s_tdata, byte_index => i - 1));
                                tx_mii_c_int (i) := '0';
                            end loop;
                            
                            -- Need to save the last input byte for output on the next beat 
                            pending_byte <= mii.get_byte (data_vector => s_tdata, byte_index => TDATA_NUM_BYTES - 1);
                            tx_state := transmitting_data;
                            s_tready <= '1';
                        end if;
                        
                     when transmitting_data =>
                        s_tready <= '1';
                        if s_tvalid = '1' then
                            if s_tlast = '1' then
                                -- The last beat of the AXI4 stream packet. Need to handle partial data.
                                if s_tkeep (TDATA_NUM_BYTES - 1) = '1' then
                                    -- Last beat was complete width.
                                    -- Transmit full width data, shuffled with the last data byte of the previous
                                    -- beat to allow for the initial start byte.
                                    tx_mii_c_int := (others => '0');
                                    mii.update_byte (data_vector => tx_mii_d_int, byte_index => 0, byte_value => pending_byte);
                                    for i in TDATA_NUM_BYTES - 1 downto 1 loop
                                        mii.update_byte (data_vector => tx_mii_d_int, byte_index => i,
                                            byte_value => mii.get_byte (data_vector => s_tdata, byte_index => i - 1));
                                    end loop;
                                
                                    -- Need to save the last input byte for output on the next beat 
                                    pending_byte <= mii.get_byte (data_vector => s_tdata, byte_index => TDATA_NUM_BYTES - 1);
                                    tx_state := transmit_final_byte;
                                elsif s_tkeep (TDATA_NUM_BYTES - 2) = '1' and s_tkeep (TDATA_NUM_BYTES - 2) = '0' then
                                    -- Last beat is one byte less than full width.
                                    -- Transmit full width data, combining last byte from previous beat in mmi lane 0
                                    -- and the other bytes from this beat shuffled.
                                    tx_mii_c_int := (others => '0');
                                    mii.update_byte (data_vector => tx_mii_d_int, byte_index => 0, byte_value => pending_byte);
                                    for i in TDATA_NUM_BYTES - 1 downto 1 loop
                                        mii.update_byte (data_vector => tx_mii_d_int, byte_index => i,
                                            byte_value => mii.get_byte (data_vector => s_tdata, byte_index => i - 1));
                                    end loop;

                                    tx_state := transmit_terminate;
                                else
                                    -- Transmit previous byte in mii lane 0.
                                    tx_mii_c_int (0) := '0';
                                    mii.update_byte (data_vector => tx_mii_d_int, byte_index => 0, byte_value => pending_byte);
                                    
                                    -- Find the number of input bytes in the final beat
                                    num_available_input_bytes := 0;
                                    for i in 1 to TDATA_NUM_BYTES - 1 loop
                                        if s_tkeep (i - 1) = '1' and s_tkeep (i) = '0' then
                                            num_available_input_bytes := i;
                                            exit;
                                        end if;
                                    end loop; 

                                    ipg_num_idles_sent <= to_unsigned (0, ipg_num_idles_sent'length);
                                    for i in 1 to TDATA_NUM_BYTES - 1 loop
                                        if i < num_available_input_bytes then
                                            -- Transmit shuffled input byte on mii lane
                                            tx_mii_c_int (i) := '0';
                                            mii.update_byte (data_vector => tx_mii_d_int, byte_index => i,
                                                byte_value => mii.get_byte (data_vector => s_tdata, byte_index => i - 1));
                                        elsif i = num_available_input_bytes then
                                            -- Transmit terminate on mii lane
                                            tx_mii_c_int (i) := '1';
                                            mii.update_byte (data_vector => tx_mii_d_int, byte_index => i,
                                                byte_value => mii.terminate);
                                        else
                                            -- Transmit idle on mii lane
                                            tx_mii_c_int (i) := '1';
                                            mii.update_byte (data_vector => tx_mii_d_int, byte_index => i,
                                                byte_value => mii.idle);
                                            ipg_num_idles_sent <= ipg_num_idles_sent + 1;
                                        end if;
                                    end loop;
                                end if;
                                
                                -- Not ready for the next AXI4 stream packet while complete transmitting Etherner frame
                                s_tready <= '0';
                            else
                                -- Transmit full width data, shuffled with the last data byte of the previous
                                -- beat to allow for the initial start byte.
                                tx_mii_c_int := (others => '0');
                                mii.update_byte (data_vector => tx_mii_d_int, byte_index => 0, byte_value => pending_byte);
                                for i in TDATA_NUM_BYTES - 1 downto 1 loop
                                    mii.update_byte (data_vector => tx_mii_d_int, byte_index => i,
                                        byte_value => mii.get_byte (data_vector => s_tdata, byte_index => i - 1));
                                end loop;
                            
                                -- Need to save the last input byte for output on the next beat 
                                pending_byte <= mii.get_byte (data_vector => s_tdata, byte_index => TDATA_NUM_BYTES - 1);
                            end if;
                        else
                            -- tvalid being de-asserted is an error condition due to a transmit
                            -- underrun. Abort the frame being transmitted.
                            -- Should cause a bad FCS to be detected by the receiver.
                            tx_mii_c_int (0) := '1';
                            mii.update_byte (data_vector => tx_mii_d_int, byte_index => 0, byte_value => mii.terminate);
                            for i in TDATA_NUM_BYTES - 1 downto 1 loop
                                mii.update_byte (data_vector => tx_mii_d_int, byte_index => i, byte_value => mii.idle);
                                tx_mii_c_int (i) := '1';
                            end loop;
                            tx_state := flushing_underrun;
                        end if;
                        
                     when transmit_terminate =>
                         -- Transmit the a Ethernet packet terminate in mii lane 0,
                         -- and idles in the other lanes.
                         tx_mii_c_int := (others => '1');
                         mii.update_byte (data_vector => tx_mii_d_int, byte_index => 0, byte_value => mii.terminate);
                         for i in TDATA_NUM_BYTES - 1 downto 1 loop
                            mii.update_byte (data_vector => tx_mii_d_int, byte_index => i, byte_value => mii.idle);
                         end loop;
                         ipg_num_idles_sent <= to_unsigned (TDATA_NUM_BYTES - 1, ipg_num_idles_sent'length);
                         tx_state := transmit_ipg;
                         s_tready <= '0';
                        
                     when transmit_final_byte =>
                         -- Transmit:
                         -- - final data byte in mii lane 0,
                         -- - terminate in mii lane 1 
                         -- - idles in other mii lanes
                         tx_mii_c_int(0) := '0';
                         mii.update_byte (data_vector => tx_mii_d_int, byte_index => 0, byte_value => pending_byte);
                         tx_mii_c_int(1) := '1';
                         mii.update_byte (data_vector => tx_mii_d_int, byte_index => 0, byte_value => mii.terminate);
                         for i in TDATA_NUM_BYTES - 1 downto 2 loop
                            mii.update_byte (data_vector => tx_mii_d_int, byte_index => i, byte_value => mii.idle);
                            tx_mii_c_int (i) := '1';
                         end loop;
                         ipg_num_idles_sent <= to_unsigned (TDATA_NUM_BYTES - 2, ipg_num_idles_sent'length);
                         tx_state := transmit_ipg;
                         s_tready <= '0';
                         
                     when transmit_ipg =>
                         -- Send idles in all mii lances
                         tx_mii_c_int := (others => '1');
                         for i in TDATA_NUM_BYTES - 1 downto 0 loop
                            mii.update_byte (data_vector => tx_mii_d_int, byte_index => i, byte_value => mii.idle);
                            tx_mii_c_int (i) := '1';
                         end loop;
                         
                         -- Add the idle bytes which are sent in beat
                         ipg_num_idles_sent <= ipg_num_idles_sent + to_unsigned (TDATA_NUM_BYTES, ipg_num_idles_sent'length);
                         
                         if ipg_num_idles_sent >= ipg_min_bytes then
                             -- Have sent at least the minimum number of idles for the IPG, 
                             -- so ready for the next AXI4 stream packet.
                             tx_state := awaiting_start;
                             s_tready <= '1';
                         else
                             -- Need to send some more idles for the IPG.
                             s_tready <= '0';
                         end if;

                     when flushing_underrun =>
                        -- Following detecting a transmit underrun, transmit idles while waiting
                        -- for the end of the AXI4 stream packet.
                        s_tready <= '1';
                        for i in mii.byte_vector_type'range loop
                            mii.update_byte (data_vector => tx_mii_d_int, byte_index => i, byte_value => mii.idle);
                            tx_mii_c_int (i) := '1';
                        end loop;
                        if s_tvalid = '1' and s_tlast = '1' then
                            -- Have seen end of AXI4 stream packet
                            tx_state := awaiting_start;
                        end if;
                        
                     when others =>
                        -- Illegal state, so reset
                        tx_state := reset_asserted;
                        s_tready <= '0';
                end case;
            end if;
        end if;
        
        tx_mii_d <= tx_mii_d_int;
        tx_mii_c <= tx_mii_c_int;
        
    end process;   
   
end Behavioral;
