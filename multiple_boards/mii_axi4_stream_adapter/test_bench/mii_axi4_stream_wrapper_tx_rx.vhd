----------------------------------------------------------------------------------
-- Company: 
-- Engineer: Chester Gillon
-- 
-- Create Date: 12/14/2026 10:18:52 PM
-- Design Name: 
-- Module Name: mii_axi4_stream_wrapper_tx_rx - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description:
--   Part of a test bench for the axi4_stream_to_mii and mii_to_axi4_stream modules.
--   Takes generic for the data width and chains together:
--      stream packet FIFO -> axi4_stream_to_mii -> mii_to_axi4_stream -> stream FIFO
--
--   The stream FIFOs are how axi4_stream_to_mii and mii_to_axi4_stream are intended to be use used in
--   a higher level design, and means:
--   a. The modules under test are driven by AMD AXI4 stream IP rather than the test bench,
--      to try and help detect usage errors.
--   b. However, no way for the test bench to inject errors such as a transmit underrun. 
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

library xpm;
use xpm.vcomponents.all;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;


entity mii_axi4_stream_wrapper_tx_rx is
    generic (TDATA_NUM_BYTES : integer);
    Port ( -- Common to all interfaces
           clock : in std_logic;
           nreset : in STD_LOGIC;
           -- Slave AXI4 stream which is the input for the Ethernet frames to send
           s_tdata : in STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
           s_tlast : in STD_LOGIC;
           s_tready : out STD_LOGIC;
           s_tvalid : in STD_LOGIC;
           s_tkeep : in STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0);
           -- Master AXI4 stream which should contain copies of the Ethernet frames sent
           m_tdata : out STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
           m_tlast : out STD_LOGIC;
           m_tready : in STD_LOGIC;
           m_tvalid : out STD_LOGIC;
           m_tkeep : out STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0));
end mii_axi4_stream_wrapper_tx_rx;

architecture Behavioral of mii_axi4_stream_wrapper_tx_rx is
    -- Prevent synthesis from merging the axi4_stream_to_mii and mii_to_axi4_stream modules.
    -- This is so that the post-synthesis or post-implementation simulation see the same ports on the module
    -- in the waveform viewer as with behavioral simulation.
    --
    -- Without this mii_c was shown as only bit 0 in the waveform viewer for
    -- post-synthesis or post-implementation simulation.
    -- (the test bench still passed with the synthesis optimisation which merged the modules).
    attribute DONT_TOUCH : string;
    attribute DONT_TOUCH of axi4_to_mii: label is "TRUE";
    attribute DONT_TOUCH of mii_to_axi4: label is "TRUE";

    signal mii_d : STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
    signal mii_c : STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0);

    signal tx_fifo_tdata : STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
    signal tx_fifo_tlast : STD_LOGIC;
    signal tx_fifo_tready : STD_LOGIC;
    signal tx_fifo_tvalid : STD_LOGIC;
    signal tx_fifo_tkeep : STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0);

    signal rx_fifo_tdata : STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0);
    signal rx_fifo_tlast : STD_LOGIC;
    signal rx_fifo_tvalid : STD_LOGIC;
    signal rx_fifo_tkeep : STD_LOGIC_VECTOR (TDATA_NUM_BYTES - 1 downto 0);
    
    -- For monitoring the IPG.
    -- Need to use DONT_TOUCH to preserve them for monitoring in post-synthesis or post-implementation simulation,
    -- given that are not output from the test harness module.
    signal min_ipg : integer;
    signal current_ipg: integer;
    signal mii_start_lane : integer;
    signal num_ipgs : integer;
    signal update_min_ipg : boolean;
    attribute DONT_TOUCH of min_ipg : signal is "TRUE";
    attribute DONT_TOUCH of current_ipg: signal is "TRUE";
    attribute DONT_TOUCH of mii_start_lane: signal is "TRUE";
    attribute DONT_TOUCH of num_ipgs: signal is "TRUE";
begin
    -- Connect a stream packet FIFO between the input and axi4_to_mii, to ensure
    -- always see a complete packet.
    tx_fifo : xpm_fifo_axis
        generic map (CLOCKING_MODE => "common_clock",
                     PACKET_FIFO => "true",
                     FIFO_DEPTH => 65536 / TDATA_NUM_BYTES, -- Enough for several packets
                     TDATA_WIDTH => TDATA_NUM_BYTES * 8,
                     EN_SIM_ASSERT_ERR => "fatal",
                     SIM_ASSERT_CHK => 1)
        port map (m_aclk => '0',
                  s_aclk => clock,
                  s_aresetn => nreset,
                  s_axis_tdata => s_tdata,
                  s_axis_tlast => s_tlast,
                  s_axis_tready => s_tready,
                  s_axis_tvalid => s_tvalid,
                  s_axis_tkeep => s_tkeep,
                  m_axis_tdata => tx_fifo_tdata,
                  m_axis_tlast => tx_fifo_tlast,
                  m_axis_tready => tx_fifo_tready,
                  m_axis_tvalid => tx_fifo_tvalid,
                  m_axis_tkeep => tx_fifo_tkeep,
                  s_axis_tstrb => (others => '1'),
                  s_axis_tid => (others => '0'),
                  s_axis_tdest => (others => '0'),
                  s_axis_tuser => (others => '0'),
                  injectsbiterr_axis => '0',
                  injectdbiterr_axis => '0');

    -- The AXI4 stream to MII adapter under test.
    -- AXI4 stream input is the output from the tx_fifo
    axi4_to_mii : entity work.axi4_stream_to_mii
        generic map (TDATA_NUM_BYTES => TDATA_NUM_BYTES)
        port map (s_axi_aclk => clock,
                  nreset => nreset,
                  s_tdata => tx_fifo_tdata,
                  s_tlast => tx_fifo_tlast,
                  s_tready => tx_fifo_tready,
                  s_tvalid => tx_fifo_tvalid,
                  s_tkeep => tx_fifo_tkeep,
                  tx_mii_d => mii_d,
                  tx_mii_c => mii_c);

    -- Perform monitoring of the MII signals, to assist with checking the operation.
    -- Currently only checks the IPG.
    mii_monitor: process (clock)
        subtype byte_type is STD_LOGIC_VECTOR (7 downto 0);
        subtype bit_vector_type is STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0); 

        -- Control symbols
        constant mii_idle      : byte_type := x"07";
        constant mii_start     : byte_type := x"FB";
        constant mii_terminate : byte_type := x"FD";

        -- Get one byte from bit vector
        function get_byte (data : in bit_vector_type; index : in integer) return byte_type is
        begin
            return data (((index + 1) * 8) - 1 downto index * 8);
        end get_byte;

        variable min_ipg_int : integer;
        variable current_ipg_int : integer;
        variable control_symbol : byte_type;
        variable current_ipg_int_del : integer;
    begin
        if (clock'EVENT and clock = '1') then
            if nreset = '0' then
                min_ipg_int := integer'high;
                current_ipg_int := 0;
                num_ipgs <= 0;
            else
                update_min_ipg <= false;
                for i in 0 to TDATA_NUM_BYTES - 1 loop
                    if mii_c(i) = '1' then
                        control_symbol  := get_byte (data => mii_d, index => i);
                        if control_symbol = mii_terminate then
                            -- Reset the IPG count when see a terminate of an Ethernet frame
                            current_ipg_int := 0;
                        elsif control_symbol = mii_idle then
                            -- Count idles within one IPG
                            current_ipg_int := current_ipg_int + 1;
                        elsif control_symbol = mii_start then
                            -- The start of the next Ethernet frame is the end of a IPG
                            mii_start_lane <= i;
                            num_ipgs <= num_ipgs + 1;
                            
                            -- Check the start is received only within the expected lane
                            assert i = 0 or i = 4
                                report "MII start on unexpected lane " & integer'image(i) severity failure;
                            
                            -- Check the minimum valid IPG is not violated.
                            -- If the axi4_stream_to_mii module is changed to implement a Deficit Idle Counter (DIC)
                            -- then this check should fail unless modified to check the average IPG.
                            assert current_ipg_int >= 12
                                report "IPG " & integer'image (current_ipg_int) & " too short" severity failure;
                            
                            -- Maintain the minimum IPG seen during the test
                            update_min_ipg <= current_ipg_int < min_ipg_int;
                        end if;
                    end if;
                end loop;

                -- Maintain the minimum IPG seen during the test.
                -- @todo This doesn't meet setup .timing at a 312.5 MHz clock.
                --       Pipelining updating min_ipg_int reduced the setup violation.
                --       The timing violation doesn't cause an issue since this is only test bench
                --       code to allow behavioral, post-synthesis functional or post-implementation functional simulation.
                --       Would need fixing to allow post-synthesis timing or post-implementation timing simulation. 
                --       Could potentially move maintaining the minimum up a level which isn't sythensised.
                if update_min_ipg then
                    min_ipg_int := current_ipg_int_del;
                end if;
                current_ipg_int_del := current_ipg_int;
            end if;

            min_ipg <= min_ipg_int;
            current_ipg <= current_ipg_int_del;
        end if;
        
    end process mii_monitor;

    -- The MII to AXI4 stream adapter under test.
    -- It's MII input is connecte to the MII output from axi4_to_mii, and
    -- runs off the the same clock since aren't testing the 10GBase-R block.
    mii_to_axi4 : entity work.mii_to_axi4_stream
        generic map (TDATA_NUM_BYTES => TDATA_NUM_BYTES)
        port map (m_axi_aclk => clock,
                  nreset => nreset,
                  m_tdata => rx_fifo_tdata,
                  m_tlast => rx_fifo_tlast,
                  m_tvalid => rx_fifo_tvalid,
                  m_tkeep => rx_fifo_tkeep,
                  rx_mii_d => mii_d,
                  rx_mii_c => mii_c);
                  
    -- Connect a stream FIFO between mii_to_axi4 and the output to buffer received
    -- packets, since mii_to_axi4 doesn't have a tready
    rx_fifo : xpm_fifo_axis
        generic map (CLOCKING_MODE => "common_clock",
                     PACKET_FIFO => "false",
                     FIFO_DEPTH => 65536 / TDATA_NUM_BYTES, -- Enough for several packets
                     TDATA_WIDTH => TDATA_NUM_BYTES * 8,
                     EN_SIM_ASSERT_ERR => "fatal",
                     SIM_ASSERT_CHK => 1)
        port map (m_aclk => '0',
                  s_aclk => clock,
                  s_aresetn => nreset,
                  s_axis_tdata => rx_fifo_tdata,
                  s_axis_tlast => rx_fifo_tlast,
                  s_axis_tready => open,
                  s_axis_tvalid => rx_fifo_tvalid,
                  s_axis_tkeep => rx_fifo_tkeep,
                  m_axis_tdata => m_tdata,
                  m_axis_tlast => m_tlast,
                  m_axis_tready => m_tready,
                  m_axis_tvalid => m_tvalid,
                  m_axis_tkeep => m_tkeep,
                  s_axis_tstrb => (others => '1'),
                  s_axis_tid => (others => '0'),
                  s_axis_tdest => (others => '0'),
                  s_axis_tuser => (others => '0'),
                  injectsbiterr_axis => '0',
                  injectdbiterr_axis => '0');
end Behavioral;
