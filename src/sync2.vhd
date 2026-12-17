library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity sync2 is
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           inpt : in STD_LOGIC;
           outpt : out STD_LOGIC);
end sync2;

architecture Behavioral of sync2 is

    signal meta : STD_LOGIC;

    attribute keep : STRING;
    attribute keep of meta : signal is "true";

begin

    regpro: process(clk, rst)
    begin
        if (rst = '1') then
            meta <= '0';
            outpt <= '0';
        elsif (rising_edge(clk)) then
            meta <= inpt;
            outpt <= meta;
        end if;
    end process;

end Behavioral;
