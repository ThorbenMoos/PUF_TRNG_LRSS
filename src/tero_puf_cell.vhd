library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tero_puf_cell is
    Generic (cycles1 : INTEGER := 5;
             cycles2 : INTEGER := 500);
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           en : in STD_LOGIC;
           raw_bit : out STD_LOGIC;
           tero_cnt : out UNSIGNED (7 downto 0);
           done : out STD_LOGIC);
end tero_puf_cell;

architecture Behavioral of tero_puf_cell is

    component tero_cell is
        Port ( tero_ctrl_a : in STD_LOGIC;
               tero_ctrl_b : in STD_LOGIC;
               tero_out_a : out STD_LOGIC;
               tero_out_b : out STD_LOGIC);
    end component;

    signal tero_ctrl, tero_clk, tero_out_b, cnt_rst, cnt_en : STD_LOGIC;
    signal cnt : UNSIGNED (7 downto 0);

    attribute keep : STRING;
    attribute keep of tero_ctrl, tero_clk, tero_out_b, cnt_rst, cnt_en, cnt : signal is "true";

begin

    tero_inst: tero_cell Port Map (tero_ctrl, tero_ctrl, tero_clk, tero_out_b);

    -- counts the oscillations
    counter: process(tero_clk, cnt_rst)
    begin
        if (cnt_rst = '1') then
            cnt <= (others => '0');
        elsif rising_edge(tero_clk) then
            if (cnt_en = '1') then
                cnt <= cnt + 1;
            end if;
        end if;
    end process;

    fsm: process(clk)
        variable cnt1 : INTEGER range 0 to cycles1;
        variable cnt2 : INTEGER range 0 to cycles2;
        variable cnt3 : INTEGER range 0 to 2;
    begin
        if rising_edge(clk) then
            if (rst = '1') then
                tero_ctrl               <= '0';
                cnt_rst                 <= '1';
                cnt_en                  <= '0';
                raw_bit                 <= '0';
                tero_cnt                <= (others => '0');
                done                    <= '0';
                cnt1                    := 0;
                cnt2                    := 0;
                cnt3                    := 0;
            else
                if (en = '1') then
                    tero_ctrl           <= '0';
                    cnt_rst             <= '1';
                    cnt_en              <= '0';
                    if (cnt1 < cycles1) then
                        cnt1            := cnt1 + 1;
                    else
                        tero_ctrl       <= '1';
                        cnt_rst         <= '0';
                        cnt_en          <= '1';
                        if (cnt2 < cycles2) then
                            cnt2        := cnt2 + 1;
                        else
                            cnt_en      <= '0';
                            if (cnt3 < 2) then
                                cnt3    := cnt3 + 1;
                            else
                                raw_bit     <= cnt(0);
                                tero_cnt    <= cnt;
                                done        <= '1';
                            end if;
                        end if;
                    end if;
                end if;
            end if;
        end if;
    end process;

end Behavioral;
