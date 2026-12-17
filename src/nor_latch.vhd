library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity nor_latch is
    Port ( nor_en_a : in STD_LOGIC;
           nor_en_b : in STD_LOGIC;
           nor_out : out STD_LOGIC;
           nor_out_n : out STD_LOGIC);
end nor_latch;

architecture Behavioral of nor_latch is

    component nor2 is
        Port ( A1 : in STD_LOGIC;
               A2 : in STD_LOGIC;
               ZN : out STD_LOGIC);
    end component;

    component buff is
        Port ( I : in STD_LOGIC;
               Z : out STD_LOGIC);
    end component;

    signal q, q_n : STD_LOGIC;

    attribute keep : STRING;
    attribute keep of q, q_n : signal is "true";

begin

    nor_l: nor2 Port Map (nor_en_a, q_n, q);
    nor_r: nor2 Port Map (nor_en_b, q, q_n);
    buf_l: buff Port Map (q, nor_out);
    buf_r: buff Port Map (q_n, nor_out_n);

end Behavioral;
