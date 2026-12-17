library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity REF_dSHARE_IPM is
    Generic (bits : INTEGER := 31;
             d : INTEGER := 2;
             irr_poly : UNSIGNED (31 downto 0) := x"80000009");
    Port ( clk : in STD_LOGIC;
           en : in STD_LOGIC;
           a : in UNSIGNED (d*bits-1 downto 0);
           c : in UNSIGNED (d*bits-1 downto 0);
           r : in UNSIGNED (((d*(d-1))/2)*bits-1 downto 0);
           b : out UNSIGNED (d*bits-1 downto 0));
end REF_dSHARE_IPM;

architecture Behavioral of REF_dSHARE_IPM is

    component MulF2n is
        Generic (bits : INTEGER := 31;
             irr_poly : UNSIGNED (31 downto 0) := x"80000009");
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : out UNSIGNED (bits-1 downto 0));
    end component;

    component FF is
        Generic ( bits : INTEGER := 7);
        Port ( clk : in STD_LOGIC;
               en : in STD_LOGIC;
               inpt : in UNSIGNED ((bits-1) downto 0);
               outpt : out UNSIGNED ((bits-1) downto 0));
    end component;

    signal rc : UNSIGNED (d*(d-1)*bits-1 downto 0);
    signal accum : UNSIGNED (d*d*bits-1 downto 0);

begin

    OuterLoop: for i in 0 to (d-1) generate
        accum((d*i+1)*bits-1 downto d*i*bits) <= a((i+1)*bits-1 downto i*bits);
        InnerLoopBi: for j in 0 to i-1 generate
            r_a: MulF2n Generic Map (bits, irr_poly) Port Map (r(((j*(2*d-j-1))/2+i-j)*bits-1 downto ((j*(2*d-j-1))/2+i-j-1)*bits), c((j+1)*bits-1 downto j*bits), rc((i*(d-1)+j+1)*bits-1 downto (i*(d-1)+j)*bits));
            accum((d*i+j+2)*bits-1 downto (d*i+j+1)*bits) <= accum((d*i+j+1)*bits-1 downto (d*i+j)*bits) XOR rc((i*(d-1)+j+1)*bits-1 downto (i*(d-1)+j)*bits);
        end generate;
        InnerLoopAi: for j in i+1 to (d-1) generate
            r_a: MulF2n Generic Map (bits, irr_poly) Port Map (r(((i*(2*d-i-1))/2+j-i)*bits-1 downto ((i*(2*d-i-1))/2+j-i-1)*bits), c((j+1)*bits-1 downto j*bits), rc((i*(d-1)+j)*bits-1 downto (i*(d-1)+j-1)*bits));
            accum((d*i+j+1)*bits-1 downto (d*i+j)*bits) <= accum((d*i+j)*bits-1 downto (d*i+j-1)*bits) XOR rc((i*(d-1)+j)*bits-1 downto (i*(d-1)+j-1)*bits);
        end generate;
        out_reg: FF Generic Map (bits) Port Map (clk, en, accum(((i+1)*d)*bits-1 downto ((i+1)*d-1)*bits), b((i+1)*bits-1 downto i*bits));
    end generate;

end Behavioral;