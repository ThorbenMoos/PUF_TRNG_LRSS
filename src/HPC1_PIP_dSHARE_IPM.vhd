library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity HPC1_PIP_dSHARE_IPM is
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
end HPC1_PIP_dSHARE_IPM;

architecture Behavioral of HPC1_PIP_dSHARE_IPM is

    component MUL_dSHARE_IPM is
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
    end component;

    component REF_dSHARE_IPM is
        Generic (bits : INTEGER := 31;
                 d : INTEGER := 2;
                 irr_poly : UNSIGNED (31 downto 0) := x"80000009");
        Port ( clk : in STD_LOGIC;
               en : in STD_LOGIC;
               a : in UNSIGNED (d*bits-1 downto 0);
               c : in UNSIGNED (d*bits-1 downto 0);
               r : in UNSIGNED (((d*(d-1))/2)*bits-1 downto 0);
               b : out UNSIGNED (d*bits-1 downto 0));
    end component;

    component FF is
        Generic ( bits : INTEGER := 7);
        Port ( clk : in STD_LOGIC;
               en : in STD_LOGIC;
               inpt : in UNSIGNED ((bits-1) downto 0);
               outpt : out UNSIGNED ((bits-1) downto 0));
    end component;

    signal a_r, b_r : UNSIGNED (d*bits-1 downto 0);

begin

    a_reg: FF Generic Map (d*bits) Port Map (clk, en, a, a_r);
    b_ref: REF_dSHARE_IPM Generic Map (bits, d, irr_poly) Port Map (clk, en, b, c, r(((d*(d-1))/2)*bits-1 downto 0), b_r);
    ab_mul: MUL_dSHARE_IPM Generic Map (bits, d, irr_poly) Port Map (clk, en, a_r, b_r, c, r((d*(d-1))*bits-1 downto ((d*(d-1))/2)*bits), z);
    
end Behavioral;