library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity nand_latch is
    Port ( nl_en_a : in STD_LOGIC;
           nl_en_b : in STD_LOGIC;
           nl_out : out STD_LOGIC;
           nl_out_n : out STD_LOGIC);
end nand_latch;

architecture Behavioral of nand_latch is

    component nand2 is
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

    nand_l: nand2 Port Map (nl_en_a, q_n, q);
    nand_r: nand2 Port Map (nl_en_b, q, q_n);
    buf_l: buff Port Map (q, nl_out);
    buf_r: buff Port Map (q_n, nl_out_n);

end Behavioral;
