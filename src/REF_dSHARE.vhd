library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity REF_dSHARE is
    Generic (bits : INTEGER := 17;
             d : INTEGER := 2);
    Port ( clk : in STD_LOGIC;
           en : in STD_LOGIC;
           a : in UNSIGNED (d*bits-1 downto 0);
           r : in UNSIGNED (((d*(d-1))/2)*bits-1 downto 0);
           b : out UNSIGNED (d*bits-1 downto 0));
end REF_dSHARE;

architecture Behavioral of REF_dSHARE is

    component FF is
        Generic ( bits : INTEGER := 7);
        Port ( clk : in STD_LOGIC;
               en : in STD_LOGIC;
               inpt : in UNSIGNED ((bits-1) downto 0);
               outpt : out UNSIGNED ((bits-1) downto 0));
    end component;

    signal accum : UNSIGNED (d*d*bits-1 downto 0);

begin

    OuterLoop: for i in 0 to (d-1) generate
        accum((d*i+1)*bits-1 downto d*i*bits) <= a((i+1)*bits-1 downto i*bits);
        InnerLoopBi: for j in 0 to i-1 generate
            accum((d*i+j+2)*bits-1 downto (d*i+j+1)*bits) <= accum((d*i+j+1)*bits-1 downto (d*i+j)*bits) XOR r(((j*(2*d-j-1))/2+i-j)*bits-1 downto ((j*(2*d-j-1))/2+i-j-1)*bits);
        end generate;
        InnerLoopAi: for j in i+1 to (d-1) generate
            accum((d*i+j+1)*bits-1 downto (d*i+j)*bits) <= accum((d*i+j)*bits-1 downto (d*i+j-1)*bits) XOR r(((i*(2*d-i-1))/2+j-i)*bits-1 downto ((i*(2*d-i-1))/2+j-i-1)*bits);
        end generate;
        out_reg: FF Generic Map (bits) Port Map (clk, en, accum(((i+1)*d)*bits-1 downto ((i+1)*d-1)*bits), b((i+1)*bits-1 downto i*bits));
    end generate;

end Behavioral;