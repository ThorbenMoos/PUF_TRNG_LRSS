library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity nor2 is
    Port ( A1 : in STD_LOGIC;
           A2 : in STD_LOGIC;
           ZN : out STD_LOGIC);
end nor2;

architecture Behavioral of nor2 is

begin

    ZN <= A1 NOR A2;

end Behavioral;
