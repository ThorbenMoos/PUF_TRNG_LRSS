library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity jitter_core is
    Generic (ro0length : INTEGER := 1;
             ro1length : INTEGER := 3;
             cntwidth : INTEGER := 24);
    Port ( ro_en : in STD_LOGIC;
           rst : in STD_LOGIC;
           arm : in STD_LOGIC;
           k : in STD_LOGIC_VECTOR (15 downto 0);
           fin : out STD_LOGIC;
           cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0));
end jitter_core;

architecture Behavioral of jitter_core is

    component ringoscillator is
        Generic (size : INTEGER := 1);
        Port ( ro_en : in STD_LOGIC;
               ro_out : out STD_LOGIC);
    end component;

    component sync2 is
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               inpt : in STD_LOGIC;
               outpt : out STD_LOGIC);
    end component;

    signal ro0_out, ro1_out, arm_s, win, win_s, fin_i : STD_LOGIC;
    signal div : UNSIGNED (15 downto 0);
    signal cnt_i : UNSIGNED (cntwidth-1 downto 0);

    attribute keep : STRING;
    attribute keep of ro0_out, ro1_out, win : signal is "true";

begin

    -- ring oscillators
    ro0: ringoscillator Generic Map (ro0length) Port Map (ro_en, ro0_out);
    ro1: ringoscillator Generic Map (ro1length) Port Map (ro_en, ro1_out);

    -- RO0 domain: one window of k RO0 periods per arm request
    arm_sync: sync2 Port Map (ro0_out, rst, arm, arm_s);

    window: process(ro0_out, rst)
    begin
        if (rst = '1') then
            win <= '0';
            fin_i <= '0';
            div <= (others => '0');
        elsif (rising_edge(ro0_out)) then
            if (win = '1') then
                if (div = UNSIGNED(k)) then
                    win <= '0';
                    fin_i <= '1';
                else
                    div <= div + 1;
                end if;
            elsif (arm_s = '1' and fin_i = '0') then
                win <= '1';
                div <= to_unsigned(1, 16);
            elsif (arm_s = '0') then
                fin_i <= '0';
            end if;
        end if;
    end process;

    -- RO1 domain: count RO1 rising edges while window open
    win_sync: sync2 Port Map (ro1_out, rst, win, win_s);

    counter: process(ro1_out, rst)
    begin
        if (rst = '1') then
            cnt_i <= (others => '0');
        elsif rising_edge(ro1_out) then
            if (win_s = '1') then
                cnt_i <= cnt_i + 1;
            end if;
        end if;
    end process;

    fin <= fin_i;
    cnt <= STD_LOGIC_VECTOR(cnt_i);

end Behavioral;
