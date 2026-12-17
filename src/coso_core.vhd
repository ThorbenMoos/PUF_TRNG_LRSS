library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity coso_core is
    Generic (ro0length : INTEGER := 1;
             ro1length : INTEGER := 1;
             cntwidth : INTEGER := 16);
    Port ( ro_en : in STD_LOGIC;
           rst : in STD_LOGIC;
           ack : in STD_LOGIC;
           req : out STD_LOGIC;
           cs_cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0));
end coso_core;

architecture Behavioral of coso_core is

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

    signal ro0_out, ro1_out, s_beat, s_beat_d, s_beat_dd, ack_s, req_i : STD_LOGIC;
    signal cnt, data : UNSIGNED (cntwidth-1 downto 0);

    attribute keep : STRING;
    attribute keep of ro0_out, ro1_out, s_beat : signal is "true";

begin

    -- ring oscillators
    ro0: ringoscillator Generic Map (ro0length) Port Map (ro_en, ro0_out);
    ro1: ringoscillator Generic Map (ro1length) Port Map (ro_en, ro1_out);

    -- sampler: RO0 sampled by RO1 gives the beat signal
    samp: FF_arst Port Map (ro1_out, rst, '1', ro0_out, s_beat);

    -- handshake to the clk domain
    ack_sync: sync2 Port Map (ro1_out, rst, ack, ack_s);

    -- beat period counter (in RO1 periods), restarted at every rising beat edge
    cs: process(ro1_out, rst)
    begin
        if (rst = '1') then
            s_beat_d <= '0';
            s_beat_dd <= '0';
            cnt <= (others => '0');
            data <= (others => '0');
            req_i <= '0';
        elsif (rising_edge(ro1_out)) then
            s_beat_d <= s_beat;
            s_beat_dd <= s_beat_d;
            if (s_beat_d = '1' and s_beat_dd = '0') then
                cnt <= to_unsigned(1, cntwidth);
                if (req_i = '0' and ack_s = '0') then
                    data <= cnt;
                    req_i <= '1';
                end if;
            else
                cnt <= cnt + 1;
            end if;
            if (req_i = '1' and ack_s = '1') then
                req_i <= '0';
            end if;
        end if;
    end process;

    req <= req_i;
    cs_cnt <= STD_LOGIC_VECTOR(data);

end Behavioral;
