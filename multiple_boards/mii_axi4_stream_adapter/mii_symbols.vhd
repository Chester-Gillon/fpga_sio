----------------------------------------------------------------------------------
-- Company: 
-- Engineer: Chester Gillon
-- 
-- Create Date: 12/05/2026 08:56:48 AM
-- Design Name: 
-- Module Name: mii_symbols - Package
-- Project Name: 
-- Target Devices: 
-- Tool Versions:  VHDL 2008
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

package mii_symbols is
    generic (TDATA_NUM_BYTES : integer);

    subtype byte_type is STD_LOGIC_VECTOR (7 downto 0);
    subtype bit_vector_type is STD_LOGIC_VECTOR ((TDATA_NUM_BYTES * 8) - 1 downto 0); 
    type byte_vector_type is array (TDATA_NUM_BYTES - 1 downto 0) of byte_type;

    constant idle      : byte_type := x"07";
    constant start     : byte_type := x"FB";
    constant terminate : byte_type := x"FD";
    constant error     : byte_type := x"FE";

    function get_byte (data_vector : in bit_vector_type; byte_index : in integer) return byte_type;
    
    procedure update_byte (data_vector : inout bit_vector_type;
                           byte_index : in integer;
                           byte_value : in byte_type);           
end;

package body mii_symbols is
    function get_byte (data_vector : in bit_vector_type; byte_index : in integer) return byte_type is
    begin
        return data_vector (((byte_index + 1) * 8) - 1 downto byte_index * 8);
    end get_byte;
    
    procedure update_byte (data_vector : inout bit_vector_type;
                           byte_index : in integer;
                           byte_value : in byte_type) is
    begin
        data_vector (((byte_index + 1) * 8) - 1 downto byte_index * 8) := byte_value;
    end update_byte;           
end mii_symbols;