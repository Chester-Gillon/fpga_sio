----------------------------------------------------------------------------------
-- Company: 
-- Engineer: Chester Gillon
-- 
-- Create Date: 12/13/2026 07:20:11 PM
-- Design Name: 
-- Module Name: mii_axi4_stream_adapter_tb - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: VHDL 2008
-- Description: 
--   Test bench for the axi4_stream_to_mii and mii_to_axi4_stream modules.
--   Sends the payload of Ethernet frames into axi4_stream_to_mii, and checks mii_to_axi4_stream
--   returns the expected packets.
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

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity mii_axi4_stream_adapter_tb is
end mii_axi4_stream_adapter_tb;

architecture test of mii_axi4_stream_adapter_tb is
    constant TDATA_NUM_BYTES: integer := 4;

    subtype byte_type is STD_LOGIC_VECTOR (7 downto 0);
    subtype bit_vector_type is STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0); 
    type byte_vector_type is array (TDATA_NUM_BYTES - 1 downto 0) of byte_type;
    
    signal stop_the_clock: boolean := false;

    -- 312.5 MHz clock when the 10GBase-R MII is configured as "narrow" 32 bits.
    constant clock_period: time := 3.2 ns;

    signal clock : std_logic := '0';
    signal nreset : STD_LOGIC := '0';
    
    signal s_tdata : STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0) := (others => '0');
    signal s_tlast : STD_LOGIC := '0';
    signal s_tready : STD_LOGIC;
    signal s_tvalid : STD_LOGIC := '0';
    signal s_tkeep : STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0) := (others => '0');

    signal m_tdata : STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0) := (others => '0');
    signal m_tlast : STD_LOGIC := '0';
    signal m_tready : STD_LOGIC;
    signal m_tvalid : STD_LOGIC := '0';
    signal m_tkeep : STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0) := (others => '0');

    constant initial_packet_len : integer := 64;
    constant final_packet_len : integer := 80;    
begin
    -- No architecture is specified, since for post-synthesis or post-implementation
    -- simulation Vivado creates a wrapper with IO bufs which uses a different
    -- architecture to that specified in mii_axi4_stream_wrapper_top.vhd
    dut: entity work.mii_axi4_stream_wrapper_top
        port map (clock => clock,
                  nreset => nreset,
                  narrow_s_tdata => s_tdata,
                  narrow_s_tlast => s_tlast,
                  narrow_s_tready => s_tready,
                  narrow_s_tvalid => s_tvalid,
                  narrow_s_tkeep => s_tkeep,
                  narrow_m_tdata => m_tdata,
                  narrow_m_tlast => m_tlast,
                  narrow_m_tready => m_tready,
                  narrow_m_tvalid => m_tvalid,
                  narrow_m_tkeep => m_tkeep);
             
    -- Generate a constant clock until the test terminates upon detecting successful completion.
    clocking: process
    begin
        while not stop_the_clock loop
            clock <= '0', '1' after clock_period / 2;
            wait for clock_period;
         end loop;
         wait;
    end process clocking;

    -- Seqence resets and the transmission of a sequence of increasing length Ethernet packets.    
    tx_sequence: process
        variable tx_packet_len : integer;
        variable num_bytes_packed : integer;
        variable last_beat : boolean;
        variable tx_test_pattern : unsigned (byte_type'range) := to_unsigned (0, byte_type'length);
    begin
        -- Assert reset at start
        nreset <= '0';
        
        -- Give time for gbl.GSR to deassert, to allow the xpm_fifo_axis to properly reset axis_pkt_cnt.
        -- Taken from https://adaptivesupport.amd.com/s/question/0D52E00006iHosjSAC/xpmfifoaxis-packet-mode-not-working?language=en_US
        -- Without this, in behavioural simulation the axis_pkt_cnt never asserted m_tvalid
        -- and /mii_axi4_stream_adapter_tb/dut/narrow/tx_fifo/axis_pkt_cnt[31:0] was reported as X.
        wait for 100 ns;
        
        -- Leave nreset asserted for 10 clocks to complete initialisation.
        for i in 0 to 10 loop
            wait on clock until falling_edge(clock); 
        end loop;
        nreset <= '1';
        
        -- Transmit packets with lengths from 64 to 80 bytes, with the data content
        -- a simple incrementing byte value.
        tx_packet_len := initial_packet_len;
        while tx_packet_len <= final_packet_len loop
            num_bytes_packed := 0;
            while num_bytes_packed < tx_packet_len loop
                if s_tready = '1' then
                    last_beat := (num_bytes_packed + TDATA_NUM_BYTES) >= tx_packet_len;
                    for byte_index in 0 to TDATA_NUM_BYTES - 1 loop
                        if num_bytes_packed < tx_packet_len then
                            s_tdata (((byte_index + 1) * 8) - 1 downto byte_index * 8) <=
                                std_logic_vector (tx_test_pattern); 
                            s_tkeep (byte_index) <= '1';
                            num_bytes_packed := num_bytes_packed + 1;
                            tx_test_pattern := tx_test_pattern + 1;
                        else
                            s_tkeep (byte_index) <= '0';
                        end if;
                    end loop;
                    s_tlast <= '1' when last_beat else '0';
                end if;
                s_tvalid <= '1';
                wait on clock until falling_edge(clock);
            end loop;
            
            tx_packet_len := tx_packet_len + 1;
            
            -- Normally try send send packets back to back, but every 1 in 5 packets
            -- introduce a delay which should insert idles in the transmitted packets.
            if (tx_packet_len mod 5) = 0 then
                s_tvalid <= '0';
                for i in 0 to tx_packet_len loop
                    wait on clock until falling_edge(clock); 
                end loop;
            end if;
        end loop;
        s_tvalid <= '0';
        wait;
    end process tx_sequence;

    -- Verify that receive the expected sequence of Ethernet packets generated by the tx_sequence process.       
    verify_rx_data: process 
        variable expected_packet_len : integer;
        variable actual_packet_len : integer;
        variable end_of_packet_seen : boolean;
        variable actual_test_pattern : unsigned (byte_type'range);
        variable expected_test_pattern : unsigned (byte_type'range) := to_unsigned (0, byte_type'length);
    begin
         -- Wait for tx_sequence process to have completed the reset
         wait on clock until falling_edge(clock) and nreset = '0'; 
        
        -- Allow the receive FIFO to empty.
        m_tready <= '1';

        expected_packet_len := initial_packet_len;
        while expected_packet_len <= final_packet_len loop
            -- Count the payload bytes in one packet, by look at all beats delmited witt tvalid
            -- until see tlast. Validates the expected sequence of values in the data bytes as go.
            actual_packet_len := 0;
            end_of_packet_seen := false;
            while not end_of_packet_seen loop
                wait on clock until rising_edge(clock) and m_tvalid = '1';
                if m_tlast = '1' then
                    -- Final beat, only check populated data bytes
                    end_of_packet_seen := true;
                    for byte_index in 0 to TDATA_NUM_BYTES - 1 loop
                        if m_tkeep(byte_index) = '1' then
                            actual_test_pattern := unsigned (m_tdata (((byte_index + 1) * 8) - 1 downto byte_index * 8));
                            assert actual_test_pattern = expected_test_pattern report "wrong test pattern" severity failure;
                            actual_packet_len := actual_packet_len + 1;
                            expected_test_pattern := expected_test_pattern + 1;
                        end if;
                    end loop;
                else
                    -- Not final beat. All data bytes are valid
                    for byte_index in 0 to TDATA_NUM_BYTES - 1 loop
                        actual_test_pattern := unsigned (m_tdata (((byte_index + 1) * 8) - 1 downto byte_index * 8));
                        assert actual_test_pattern = expected_test_pattern report "wrong test pattern" severity failure;
                        actual_packet_len := actual_packet_len + 1;
                        expected_test_pattern := expected_test_pattern + 1;
                    end loop;
                end if;
            end loop;

            -- Check the packet length was as expected.            
            assert actual_packet_len = expected_packet_len report "wrong packet len" severity failure;
            expected_packet_len := expected_packet_len + 1;
        end loop;
        
        report "Test complete after receiving packets with lengths " &
            integer'image(initial_packet_len) & " .. " & integer'image(final_packet_len);
        stop_the_clock <= true;
        wait;
    end process verify_rx_data;
end test;
