library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity arb_puf_cell is
    Generic (cycles1 : INTEGER := 5;
             cycles2 : INTEGER := 500;
             challenge : STD_LOGIC_VECTOR (3 downto 0) := "0110");
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           en : in STD_LOGIC;
           raw_bit : out STD_LOGIC;
           raw_bit_n : out STD_LOGIC;
           done : out STD_LOGIC);
end arb_puf_cell;

architecture Behavioral of arb_puf_cell is

    component arbiter4 is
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
    end component;

    signal arb_start, arb_out_a, arb_out_b : STD_LOGIC;
    signal arb_sel : STD_LOGIC_VECTOR (3 downto 0);

    attribute keep : STRING;
    attribute keep of arb_start, arb_out_a, arb_out_b, arb_sel : signal is "true";

begin

    arb_sel <= challenge;

    arb_inst: arbiter4 Port Map (arb_start, arb_start, arb_sel(0), arb_sel(1), arb_sel(2), arb_sel(3), arb_sel(0), arb_sel(1), arb_sel(2), arb_sel(3), arb_out_a, arb_out_b);

    fsm: process(clk)
        variable cnt1 : INTEGER range 0 to cycles1;
        variable cnt2 : INTEGER range 0 to cycles2;
    begin
        if rising_edge(clk) then
            if (rst = '1') then
                arb_start               <= '0';
                raw_bit                 <= '0';
                raw_bit_n               <= '0';
                done                    <= '0';
                cnt1                    := 0;
                cnt2                    := 0;
            else
                if (en = '1') then
                    arb_start           <= '0';
                    if (cnt1 < cycles1) then
                        cnt1            := cnt1 + 1;
                    else
                        arb_start       <= '1';
                        if (cnt2 < cycles2) then
                            cnt2        := cnt2 + 1;
                        else
                            raw_bit     <= arb_out_a;
                            raw_bit_n   <= arb_out_b;
                            done        <= '1';
                        end if;
                    end if;
                end if;
            end if;
        end if;
    end process;

end Behavioral;
