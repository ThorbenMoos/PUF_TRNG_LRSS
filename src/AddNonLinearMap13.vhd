library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity AddNonLinearMap13 is
    Port ( a : in UNSIGNED (12 downto 0);
           b : in UNSIGNED (12 downto 0);
           c : out UNSIGNED (12 downto 0));
end AddNonLinearMap13;

architecture Behavioral of AddNonLinearMap13 is

	component AddModMersenne is
		Generic ( bits : INTEGER := 13);
		Port ( a : in UNSIGNED (bits-1 downto 0);
			   b : in UNSIGNED (bits-1 downto 0);
			   c : out UNSIGNED (bits-1 downto 0));
	end component;
    
    signal ab : UNSIGNED(12 downto 0);

begin

    ADD1: AddModMersenne Generic Map (13) Port Map (a, b, ab);
    c <= ab(1) & ab(3) & ab(4) & ab(2) & ab(0) & ab(10) & ab(9) & ab(11) & ab(6) & ab(8) &ab(7) & ab(5) & ab(12);

end Behavioral;