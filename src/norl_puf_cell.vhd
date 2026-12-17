library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity norl_puf_cell is
    Generic (cycles1 : INTEGER := 5;
             cycles2 : INTEGER := 500);
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           en : in STD_LOGIC;
           raw_bit : out STD_LOGIC;
           raw_bit_n : out STD_LOGIC;
           done : out STD_LOGIC);
end norl_puf_cell;

architecture Behavioral of norl_puf_cell is

    component nor_latch is
        Port ( nor_en_a : in STD_LOGIC;
               nor_en_b : in STD_LOGIC;
               nor_out : out STD_LOGIC;
               nor_out_n : out STD_LOGIC);
    end component;

    signal nor_en, nor_out, nor_out_n : STD_LOGIC;

    attribute keep : STRING;
    attribute keep of nor_en, nor_out, nor_out_n : signal is "true";

begin

    nor_inst: nor_latch Port Map (nor_en, nor_en, nor_out, nor_out_n);

    fsm: process(clk)
        variable cnt1 : INTEGER range 0 to cycles1;
        variable cnt2 : INTEGER range 0 to cycles2;
    begin
        if rising_edge(clk) then
            if (rst = '1') then
                nor_en                  <= '0';
                raw_bit                 <= '0';
                raw_bit_n               <= '0';
                done                    <= '0';
                cnt1                    := 0;
                cnt2                    := 0;
            else
                if (en = '1') then
                    nor_en              <= '1';
                    if (cnt1 < cycles1) then
                        cnt1            := cnt1 + 1;
                    else
                        nor_en          <= '0';
                        if (cnt2 < cycles2) then
                            cnt2        := cnt2 + 1;
                        else
                            raw_bit     <= nor_out;
                            raw_bit_n   <= nor_out_n;
                            done        <= '1';
                        end if;
                    end if;
                end if;
            end if;
        end if;
    end process;

end Behavioral;
