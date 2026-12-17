library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity AddNonLinearMap7 is
    Port ( a : in UNSIGNED (6 downto 0);
           b : in UNSIGNED (6 downto 0);
           c : out UNSIGNED (6 downto 0));
end AddNonLinearMap7;

architecture Behavioral of AddNonLinearMap7 is

    component AddModMersenne is
		Generic ( bits : INTEGER := 7);
		Port ( a : in UNSIGNED (bits-1 downto 0);
			   b : in UNSIGNED (bits-1 downto 0);
			   c : out UNSIGNED (bits-1 downto 0));
    end component;
    
    signal ab : UNSIGNED(6 downto 0);

begin

    ADD1: AddModMersenne Generic Map (7) Port Map (a, b, ab);
    c <= ab(5) & ab(0) & ab(3) & ab(1) & ab(6) & ab(4) & ab(2);

end Behavioral;