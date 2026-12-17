library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity PriviumLight is
    Generic (bits : INTEGER := 7;
             output_words : INTEGER := 12);
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           en : in STD_LOGIC;
           seed : in UNSIGNED (24*bits-1 downto 0);
           stream_out : out UNSIGNED (bits*output_words-1 downto 0));
end PriviumLight;

architecture Behavioral of PriviumLight is

    component AddModMersenne is
        Generic ( bits : INTEGER := 7);
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : out UNSIGNED (bits-1 downto 0));
    end component;

    component AddNonLinearMap7 is
        Port ( a : in UNSIGNED (6 downto 0);
               b : in UNSIGNED (6 downto 0);
               c : out UNSIGNED (6 downto 0));
    end component;

    component AddNonLinearMap13 is
        Port ( a : in UNSIGNED (12 downto 0);
               b : in UNSIGNED (12 downto 0);
               c : out UNSIGNED (12 downto 0));
    end component;

    component AddNonLinearMap19 is
        Port ( a : in UNSIGNED (18 downto 0);
               b : in UNSIGNED (18 downto 0);
               c : out UNSIGNED (18 downto 0));
    end component;

    type cycle_states is array (0 to output_words) of UNSIGNED (24*bits-1 downto 0);
    signal state : cycle_states;
    type cycle_words is array (0 to output_words-1) of UNSIGNED (bits-1 downto 0);
    signal t1, t2, n1, n2, nt1, nt2, fb1, fb2 : cycle_words;

begin

    StateUpdate: process(clk)
    begin
        if (rising_edge(clk)) then
            if (rst = '1') then
                state(0) <= seed;
            else
                if (en = '1') then
                    state(0) <= state(output_words);
                end if;
            end if;
        end if;
    end process;

    MultipleCycles: for i in 1 to output_words generate
        ADD1: AddModMersenne Generic Map (bits) Port Map (state(i-1)(5*bits-1 downto 4*bits), state(i-1)(11*bits-1 downto 10*bits), t1(i-1));
        ADD2: AddModMersenne Generic Map (bits) Port Map (state(i-1)(18*bits-1 downto 17*bits), state(i-1)(24*bits-1 downto 23*bits), t2(i-1));
        NLM7: if (bits = 7) generate
            NLM1: AddNonLinearMap7 Port Map (state(i-1)(9*bits-1 downto 8*bits), state(i-1)(10*bits-1 downto 9*bits), n1(i-1));
            NLM2: AddNonLinearMap7 Port Map (state(i-1)(22*bits-1 downto 21*bits), state(i-1)(23*bits-1 downto 22*bits), n2(i-1));
        end generate;
        NLM13: if (bits = 13) generate
            NLM1: AddNonLinearMap13 Port Map (state(i-1)(9*bits-1 downto 8*bits), state(i-1)(10*bits-1 downto 9*bits), n1(i-1));
            NLM2: AddNonLinearMap13 Port Map (state(i-1)(22*bits-1 downto 21*bits), state(i-1)(23*bits-1 downto 22*bits), n2(i-1));
        end generate;
        NLM19: if (bits = 19) generate
            NLM1: AddNonLinearMap19 Port Map (state(i-1)(9*bits-1 downto 8*bits), state(i-1)(10*bits-1 downto 9*bits), n1(i-1));
            NLM2: AddNonLinearMap19 Port Map (state(i-1)(22*bits-1 downto 21*bits), state(i-1)(23*bits-1 downto 22*bits), n2(i-1));
        end generate;
        ADD3: AddModMersenne Generic Map (bits) Port Map (t1(i-1), n1(i-1), nt1(i-1));
        ADD4: AddModMersenne Generic Map (bits) Port Map (nt1(i-1), state(i-1)(20*bits-1 downto 19*bits), fb1(i-1));
        ADD5: AddModMersenne Generic Map (bits) Port Map (t2(i-1), n2(i-1), nt2(i-1));
        ADD6: AddModMersenne Generic Map (bits) Port Map (nt2(i-1), state(i-1)(7*bits-1 downto 6*bits), fb2(i-1));
        ADD7: AddModMersenne Generic Map (bits) Port Map (t1(output_words-i), t2(output_words-i), stream_out(bits*i-1 downto bits*(i-1)));

        -- State Update
        state(i) <= state(i-1)(23*bits-1 downto 11*bits) & fb1(i-1) & state(i-1)(10*bits-1 downto 0) & fb2(i-1);
    end generate;

end Behavioral;
