library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity CUBE_dSHARE_IPM is
    Generic (bits : INTEGER := 31;
             d : INTEGER := 2;
             irr_poly : UNSIGNED (31 downto 0) := x"80000009");
    Port ( clk : in STD_LOGIC;
           en : in STD_LOGIC;
           a : in UNSIGNED (d*bits-1 downto 0);
           c : in UNSIGNED (d*bits-1 downto 0);
           r : in UNSIGNED ((d*(d-1))*bits-1 downto 0);
           a_cube : out UNSIGNED (d*bits-1 downto 0));
end CUBE_dSHARE_IPM;

architecture Behavioral of CUBE_dSHARE_IPM is

    component HPC1_PIP_dSHARE_IPM is
        Generic (bits : INTEGER := 31;
                 d : INTEGER := 2;
                 irr_poly : UNSIGNED (31 downto 0) := x"80000009");
        Port ( clk : in STD_LOGIC;
               en : in STD_LOGIC;
               a : in UNSIGNED (d*bits-1 downto 0);
               b : in UNSIGNED (d*bits-1 downto 0);
               c : in UNSIGNED (d*bits-1 downto 0);
               r : in UNSIGNED ((d*(d-1))*bits-1 downto 0);
               z : out UNSIGNED (d*bits-1 downto 0));
    end component;

    component MulF2n is
        Generic (bits : INTEGER := 31;
                 irr_poly : UNSIGNED (31 downto 0) := x"80000009");
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : out UNSIGNED (bits-1 downto 0));
    end component;

    signal a_sq, ac_sq : UNSIGNED (d*bits-1 downto 0);

begin

    SQ: for i in 0 to d-1 generate
        SQA: MulF2n Generic Map (bits, irr_poly) Port Map (a((i+1)*bits-1 downto i*bits), a((i+1)*bits-1 downto i*bits), a_sq((i+1)*bits-1 downto i*bits));
        SQC: MulF2n Generic Map (bits, irr_poly) Port Map (a_sq((i+1)*bits-1 downto i*bits), c((i+1)*bits-1 downto i*bits), ac_sq((i+1)*bits-1 downto i*bits));
    end generate;
    CUBE: HPC1_PIP_dSHARE_IPM Generic Map (bits, d, irr_poly) Port Map (clk, en, ac_sq, a, c, r, a_cube);
    
end Behavioral;