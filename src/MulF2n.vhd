library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity MulF2n is
    Generic (bits : INTEGER := 31;
             irr_poly : UNSIGNED (31 downto 0) := x"80000009");
    Port ( a : in UNSIGNED (bits-1 downto 0);
           b : in UNSIGNED (bits-1 downto 0);
           c : out UNSIGNED (bits-1 downto 0));
end MulF2n;

architecture Behavioral of MulF2n is

    type mul_state is array (0 to 2*bits-2) of UNSIGNED(2*bits-1 downto 0);
    signal c_tmp : mul_state;
    
begin

    c_tmp(0) <= (2*bits-1 downto bits => '0') & (a AND (bits-1 downto 0 => b(0)));
    Mul: for i in 1 to bits-1 generate
        c_tmp(i) <= c_tmp(i-1) XOR ((2*bits-1 downto bits+i => '0') & (a AND (bits-1 downto 0 => b(i))) & (i-1 downto 0 => '0'));
    end generate;
    Red: for i in bits-1 downto 2 generate
        c_tmp(2*bits-(i+1)) <= c_tmp(2*bits-(i+2)) XOR ((2*bits-1 downto bits+i => '0') & (irr_poly(bits downto 0) AND (bits downto 0 => c_tmp(2*bits-(i+2))(bits+i-1))) & (i-2 downto 0 => '0'));
    end generate;
    c_tmp(2*bits-2) <= c_tmp(2*bits-3) XOR ((2*bits-1 downto bits+1 => '0') & (irr_poly(bits downto 0) AND (bits downto 0 => c_tmp(2*bits-3)(bits))));
    c <= c_tmp(2*bits-2)(bits-1 downto 0);

end Behavioral;