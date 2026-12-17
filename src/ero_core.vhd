library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ero_core is
    Generic (ro1length : INTEGER := 1;
             ro2length : INTEGER := 3;
             divider : INTEGER := 1000);
    Port ( ro_en : in STD_LOGIC;
           rst : in STD_LOGIC;
           ack : in STD_LOGIC;
           req : out STD_LOGIC;
           raw_bit : out STD_LOGIC);
end ero_core;

architecture Behavioral of ero_core is

    component ringoscillator is
        Generic (size : INTEGER := 1);
        Port ( ro_en : in STD_LOGIC;
               ro_out : out STD_LOGIC);
    end component;

    component FF_arst is
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               inpt : in STD_LOGIC;
               outpt : out STD_LOGIC);
    end component;

    component sync2 is
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               inpt : in STD_LOGIC;
               outpt : out STD_LOGIC);
    end component;

    signal ro1_out, ro2_out, tc, tc_d, sample, ack_s, req_i, data : STD_LOGIC;
    signal div_cnt : INTEGER range 0 to divider-1;

    attribute keep : STRING;
    attribute keep of ro1_out, ro2_out, tc, sample : signal is "true";

begin

    -- ring oscillators
    ro1: ringoscillator Generic Map (ro1length) Port Map (ro_en, ro1_out);
    ro2: ringoscillator Generic Map (ro2length) Port Map (ro_en, ro2_out);

    -- frequency divider of RO2
    div: process(ro2_out, rst)
    begin
        if (rst = '1') then
            div_cnt <= 0;
        elsif (rising_edge(ro2_out)) then
            if (div_cnt = divider-1) then
                div_cnt <= 0;
            else
                div_cnt <= div_cnt + 1;
            end if;
        end if;
    end process;

    tc <= '1' when (div_cnt = divider-1) else '0';

    -- sampler: RO1 sampled by RO2 at the terminal count
    samp: FF_arst Port Map (ro2_out, rst, tc, ro1_out, sample);

    -- handshake to the clk domain
    ack_sync: sync2 Port Map (ro2_out, rst, ack, ack_s);

    hs: process(ro2_out, rst)
    begin
        if (rst = '1') then
            tc_d <= '0';
            req_i <= '0';
            data <= '0';
        elsif (rising_edge(ro2_out)) then
            tc_d <= tc;
            if (req_i = '0') then
                if (tc_d = '1' and ack_s = '0') then
                    data <= sample;
                    req_i <= '1';
                end if;
            elsif (ack_s = '1') then
                req_i <= '0';
            end if;
        end if;
    end process;

    req <= req_i;
    raw_bit <= data;

end Behavioral;
