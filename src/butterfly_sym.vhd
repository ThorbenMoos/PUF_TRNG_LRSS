library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity butterfly_sym is
    Port ( bf_e_a : in STD_LOGIC;
           bf_setn_a : in STD_LOGIC;
           bf_rn_a : in STD_LOGIC;
           bf_e_b : in STD_LOGIC;
           bf_setn_b : in STD_LOGIC;
           bf_rn_b : in STD_LOGIC;
           bf_out_a : out STD_LOGIC;
           bf_out_b : out STD_LOGIC);
end butterfly_sym;

architecture Behavioral of butterfly_sym is

    component latch is
        Port ( LAT_E : in STD_LOGIC;
               LAT_SETN : in STD_LOGIC;
               LAT_RN : in STD_LOGIC;
               LAT_D : in STD_LOGIC;
               LAT_Q : out STD_LOGIC);
    end component;

    component buff is
        Port ( I : in STD_LOGIC;
               Z : out STD_LOGIC);
    end component;

    signal lt1_out, lt2_out : STD_LOGIC;

    attribute keep : STRING;
    attribute keep of lt1_out, lt2_out : signal is "true";

begin

    latch_l: latch Port Map (bf_e_a, bf_setn_a, bf_rn_a, lt2_out, lt1_out);
    latch_r: latch Port Map (bf_e_b, bf_setn_b, bf_rn_b, lt1_out, lt2_out);
    buf_l: buff Port Map (lt1_out, bf_out_a);
    buf_r: buff Port Map (lt2_out, bf_out_b);

end Behavioral;
