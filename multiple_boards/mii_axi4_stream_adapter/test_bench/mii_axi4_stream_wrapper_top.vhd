----------------------------------------------------------------------------------
-- Company: 
-- Engineer: Chester Gillon
-- 
-- Create Date: 12/14/2026 09:48:25 PM
-- Design Name: 
-- Module Name: mii_axi4_stream_wrapper_top - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description:
--   Top level wrapper for use in a test bench of axi4_stream_to_mii and mii_to_axi4_stream.
--   Wraps mii_axi4_stream_wrapper_tx_rx so that no generic parameters in this module.
--   As a result this module can be used as the top level for synthesis to allow post-synthesis
--   or post-implementation simulation.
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
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity mii_axi4_stream_wrapper_top is
    Port ( -- Common to all interfaces
           clock : std_logic;
           nreset : in STD_LOGIC;
           -- Narrow slave AXI4 stream which is the input for the Ethernet frames to send
           narrow_s_tdata : in STD_LOGIC_VECTOR (31 downto 0);
           narrow_s_tlast : in STD_LOGIC;
           narrow_s_tready : out STD_LOGIC;
           narrow_s_tvalid : in STD_LOGIC;
           narrow_s_tkeep : in STD_LOGIC_VECTOR (3 downto 0);
           -- Narow master AXI4 stream which should contain copies of the Ethernet frames sent
           narrow_m_tdata : out STD_LOGIC_VECTOR (31 downto 0);
           narrow_m_tlast : out STD_LOGIC;
           narrow_m_tready : in STD_LOGIC;
           narrow_m_tvalid : out STD_LOGIC;
           narrow_m_tkeep : out STD_LOGIC_VECTOR (3 downto 0));
end mii_axi4_stream_wrapper_top;

architecture Behavioral of mii_axi4_stream_wrapper_top is

begin
    narrow : entity work.mii_axi4_stream_wrapper_tx_rx (Behavioral)
        generic map (TDATA_NUM_BYTES => 4)
        port map (clock => clock,
                  nreset => nreset,
                  s_tdata => narrow_s_tdata,
                  s_tlast => narrow_s_tlast,
                  s_tready => narrow_s_tready,
                  s_tvalid => narrow_s_tvalid,
                  s_tkeep => narrow_s_tkeep,
                  m_tdata => narrow_m_tdata,
                  m_tlast => narrow_m_tlast,
                  m_tready => narrow_m_tready,
                  m_tvalid => narrow_m_tvalid,
                  m_tkeep => narrow_m_tkeep);
end Behavioral;
