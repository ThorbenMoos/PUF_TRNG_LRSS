library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity arbiter4 is
    Port ( arb_start_a : in STD_LOGIC;
           arb_start_b : in STD_LOGIC;
           arb_sel_a0 : in STD_LOGIC;
           arb_sel_a1 : in STD_LOGIC;
           arb_sel_a2 : in STD_LOGIC;
           arb_sel_a3 : in STD_LOGIC;
           arb_sel_b0 : in STD_LOGIC;
           arb_sel_b1 : in STD_LOGIC;
           arb_sel_b2 : in STD_LOGIC;
           arb_sel_b3 : in STD_LOGIC;
           arb_out_a : out STD_LOGIC;
           arb_out_b : out STD_LOGIC);
end arbiter4;

architecture Behavioral of arbiter4 is

    component mux2 is
        Port ( I0 : in STD_LOGIC;
               I1 : in STD_LOGIC;
               S : in STD_LOGIC;
               Z : out STD_LOGIC);
    end component;

    component nand2 is
        Port ( A1 : in STD_LOGIC;
               A2 : in STD_LOGIC;
               ZN : out STD_LOGIC);
    end component;

    component buff is
        Port ( I : in STD_LOGIC;
               Z : out STD_LOGIC);
    end component;

    signal t0, t1, t2, t3, b0, b1, b2, b3, q, q_n : STD_LOGIC;

    attribute keep : STRING;
    attribute keep of t0, t1, t2, t3, b0, b1, b2, b3, q, q_n : signal is "true";

begin

    mux_t_0: mux2 Port Map (arb_start_a, arb_start_b, arb_sel_a0, t0);
    mux_b_0: mux2 Port Map (arb_start_b, arb_start_a, arb_sel_b0, b0);
    mux_t_1: mux2 Port Map (t0, b0, arb_sel_a1, t1);
    mux_b_1: mux2 Port Map (b0, t0, arb_sel_b1, b1);
    mux_t_2: mux2 Port Map (t1, b1, arb_sel_a2, t2);
    mux_b_2: mux2 Port Map (b1, t1, arb_sel_b2, b2);
    mux_t_3: mux2 Port Map (t2, b2, arb_sel_a3, t3);
    mux_b_3: mux2 Port Map (b2, t2, arb_sel_b3, b3);

    nand_t: nand2 Port Map (t3, q_n, q);
    nand_b: nand2 Port Map (b3, q, q_n);
    buf_t: buff Port Map (q, arb_out_a);
    buf_b: buff Port Map (q_n, arb_out_b);

end Behavioral;
