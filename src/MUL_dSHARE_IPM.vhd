library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity MUL_dSHARE_IPM is
    Generic (bits : INTEGER := 31;
             d : INTEGER := 2;
             irr_poly : UNSIGNED (31 downto 0) := x"80000009");
    Port ( clk : in STD_LOGIC;
           en : in STD_LOGIC;
           a : in UNSIGNED (d*bits-1 downto 0);
           b : in UNSIGNED (d*bits-1 downto 0);
           c : in UNSIGNED (d*bits-1 downto 0);
           r : in UNSIGNED (((d*(d-1))/2)*bits-1 downto 0);
           z : out UNSIGNED (d*bits-1 downto 0));
end MUL_dSHARE_IPM;

architecture Behavioral of MUL_dSHARE_IPM is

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

    signal aibi, aibic, aibic_r : UNSIGNED (d*bits-1 downto 0);
    signal aibj, aibjr, aibjr_r, aibjrc : UNSIGNED (d*(d-1)*bits-1 downto 0);
    signal accum : UNSIGNED (d*d*bits-1 downto 0);

begin

    OuterLoop: for i in 0 to (d-1) generate
        aibi_m: MulF2n Generic Map (bits, irr_poly) Port Map (a((i+1)*bits-1 downto i*bits), b((i+1)*bits-1 downto i*bits), aibi((i+1)*bits-1 downto i*bits));
        aibic_m: MulF2n Generic Map (bits, irr_poly) Port Map (aibi((i+1)*bits-1 downto i*bits), c((i+1)*bits-1 downto i*bits), aibic((i+1)*bits-1 downto i*bits));
        accum((d*i+1)*bits-1 downto d*i*bits) <= aibic_r((i+1)*bits-1 downto i*bits);
        InnerLoopBi: for j in 0 to i-1 generate
            aibj_m: MulF2n Generic Map (bits, irr_poly) Port Map (a((i+1)*bits-1 downto i*bits), b((j+1)*bits-1 downto j*bits), aibj((i*(d-1)+j+1)*bits-1 downto (i*(d-1)+j)*bits));
            aibjr((i*(d-1)+j+1)*bits-1 downto (i*(d-1)+j)*bits) <= aibj((i*(d-1)+j+1)*bits-1 downto (i*(d-1)+j)*bits) XOR r(((j*(2*d-j-1))/2+i-j)*bits-1 downto ((j*(2*d-j-1))/2+i-j-1)*bits);
            aibjrc_m: MulF2n Generic Map (bits, irr_poly) Port Map (aibjr_r((i*(d-1)+j+1)*bits-1 downto (i*(d-1)+j)*bits), c((j+1)*bits-1 downto j*bits), aibjrc((i*(d-1)+j+1)*bits-1 downto (i*(d-1)+j)*bits));
            accum((d*i+j+2)*bits-1 downto (d*i+j+1)*bits) <= accum((d*i+j+1)*bits-1 downto (d*i+j)*bits) XOR aibjrc((i*(d-1)+j+1)*bits-1 downto (i*(d-1)+j)*bits);
        end generate;
        InnerLoopAi: for j in i+1 to (d-1) generate
            aibj_m: MulF2n Generic Map (bits, irr_poly) Port Map (a((i+1)*bits-1 downto i*bits), b((j+1)*bits-1 downto j*bits), aibj((i*(d-1)+j)*bits-1 downto (i*(d-1)+j-1)*bits));
            aibjr((i*(d-1)+j)*bits-1 downto (i*(d-1)+j-1)*bits) <= aibj((i*(d-1)+j)*bits-1 downto (i*(d-1)+j-1)*bits) XOR r(((i*(2*d-i-1))/2+j-i)*bits-1 downto ((i*(2*d-i-1))/2+j-i-1)*bits);
            aibjrc_m: MulF2n Generic Map (bits, irr_poly) Port Map (aibjr_r((i*(d-1)+j)*bits-1 downto (i*(d-1)+j-1)*bits), c((j+1)*bits-1 downto j*bits), aibjrc((i*(d-1)+j)*bits-1 downto (i*(d-1)+j-1)*bits));
            accum((d*i+j+1)*bits-1 downto (d*i+j)*bits) <= accum((d*i+j)*bits-1 downto (d*i+j-1)*bits) XOR aibjrc((i*(d-1)+j)*bits-1 downto (i*(d-1)+j-1)*bits);
        end generate;
        z((i+1)*bits-1 downto i*bits) <= accum(((i+1)*d)*bits-1 downto ((i+1)*d-1)*bits);
    end generate;

    aibic_reg: FF Generic Map (d*bits) Port Map (clk, en, aibic, aibic_r);
    aibjr_reg: FF Generic Map (d*(d-1)*bits) Port Map (clk, en, aibjr, aibjr_r);

end Behavioral;