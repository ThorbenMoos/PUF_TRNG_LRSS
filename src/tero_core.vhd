library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- TERO TRNG core: the point-symmetric tero_cell macro plus a counter of its
-- oscillations. cnt_en freezes the counter so that it can be read safely in
-- the clk domain (two clk cycles after cnt_en is lowered).

entity tero_core is
    Generic (cntwidth : INTEGER := 8);
    Port ( ctrl : in STD_LOGIC;
           cnt_rst : in STD_LOGIC;
           cnt_en : in STD_LOGIC;
           cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0));
end tero_core;

architecture Behavioral of tero_core is

    component tero_cell is
        Port ( tero_ctrl_a : in STD_LOGIC;
               tero_ctrl_b : in STD_LOGIC;
               tero_out_a : out STD_LOGIC;
               tero_out_b : out STD_LOGIC);
    end component;

    signal tero_clk, tero_out_b : STD_LOGIC;
    signal cnt_i : UNSIGNED (cntwidth-1 downto 0);

    attribute keep : STRING;
    attribute keep of tero_clk, tero_out_b : signal is "true";

begin

    -- tero cell
    tero_inst: tero_cell Port Map (ctrl, ctrl, tero_clk, tero_out_b);

    -- counts the oscillations
    counter: process(tero_clk, cnt_rst)
    begin
        if (cnt_rst = '1') then
            cnt_i <= (others => '0');
        elsif rising_edge(tero_clk) then
            if (cnt_en = '1') then
                cnt_i <= cnt_i + 1;
            end if;
        end if;
    end process;

    cnt <= STD_LOGIC_VECTOR(cnt_i);

end Behavioral;
