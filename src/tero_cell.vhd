library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tero_cell is
    Port ( tero_ctrl_a : in STD_LOGIC;
           tero_ctrl_b : in STD_LOGIC;
           tero_out_a : out STD_LOGIC;
           tero_out_b : out STD_LOGIC);
end tero_cell;

architecture Behavioral of tero_cell is

    component nand2 is
        Port ( A1 : in STD_LOGIC;
               A2 : in STD_LOGIC;
               ZN : out STD_LOGIC);
    end component;

    component inv is
        Port ( I : in STD_LOGIC;
               ZN : out STD_LOGIC);
    end component;

    component buff is
        Port ( I : in STD_LOGIC;
               Z : out STD_LOGIC);
    end component;

    signal n_l, m_l, a_loop, n_r, m_r, b_loop : STD_LOGIC;

    attribute keep : STRING;
    attribute keep of n_l, m_l, a_loop, n_r, m_r, b_loop : signal is "true";

begin

    nand_l: nand2 Port Map (tero_ctrl_a, b_loop, n_l);
    inv_l1: inv Port Map (n_l, m_l);
    inv_l2: inv Port Map (m_l, a_loop);
    nand_r: nand2 Port Map (tero_ctrl_b, a_loop, n_r);
    inv_r1: inv Port Map (n_r, m_r);
    inv_r2: inv Port Map (m_r, b_loop);
    buf_l: buff Port Map (a_loop, tero_out_a);
    buf_r: buff Port Map (b_loop, tero_out_b);

end Behavioral;
