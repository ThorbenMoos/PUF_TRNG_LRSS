library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity AddNonLinearMap19 is
    Port ( a : in UNSIGNED (18 downto 0);
		   b : in UNSIGNED (18 downto 0);
		   c : out UNSIGNED (18 downto 0));
end AddNonLinearMap19;

architecture Behavioral of AddNonLinearMap19 is

	component AddModMersenne is
		Generic ( bits : INTEGER := 19);
		Port ( a : in UNSIGNED (bits-1 downto 0);
			   b : in UNSIGNED (bits-1 downto 0);
			   c : out UNSIGNED (bits-1 downto 0));
	end component;

    signal ab : UNSIGNED(18 downto 0);

begin

    ADD1: AddModMersenne Generic Map (19) Port Map (a, b, ab);
    c <= ab(14) & ab(2) & ab(17) & ab(6) & ab(11) & ab(0) & ab(9) & ab(18) & ab(3) & ab(13) & ab(5) & ab(16) & ab(8) & ab(1) & ab(12) & ab(4) & ab(15) & ab(7) & ab(10);

end Behavioral;
