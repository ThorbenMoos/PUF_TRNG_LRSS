library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity jitter_meas is
    Generic (ro0length : INTEGER := 1;
             ro1length : INTEGER := 3;
             cntwidth : INTEGER := 24;
             log2n : INTEGER := 12;
             dwidth : INTEGER := 8;
             timeout : INTEGER := 1048575);
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           en : in STD_LOGIC;
           k : in STD_LOGIC_VECTOR (15 downto 0);
           first_cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0);
           sum_d : out STD_LOGIC_VECTOR (dwidth+log2n-1 downto 0);
           sum_d2 : out STD_LOGIC_VECTOR (2*dwidth+log2n-1 downto 0);
           ovf : out STD_LOGIC;
           fail : out STD_LOGIC;
           done : out STD_LOGIC);
end jitter_meas;

architecture Behavioral of jitter_meas is

    component jitter_core is
        Generic (ro0length : INTEGER := 1;
                 ro1length : INTEGER := 3;
                 cntwidth : INTEGER := 24);
        Port ( ro_en : in STD_LOGIC;
               rst : in STD_LOGIC;
               arm : in STD_LOGIC;
               k : in STD_LOGIC_VECTOR (15 downto 0);
               fin : out STD_LOGIC;
               cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0));
    end component;

    component sync2 is
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               inpt : in STD_LOGIC;
               outpt : out STD_LOGIC);
    end component;

    constant dmax : INTEGER := 2**(dwidth-1)-1;

    signal ro_enable, core_reset, arm, fin, fin_s : STD_LOGIC;
    signal cnt : STD_LOGIC_VECTOR (cntwidth-1 downto 0);
    signal c0 : UNSIGNED (cntwidth-1 downto 0);
    signal acc_d : SIGNED (dwidth+log2n-1 downto 0);
    signal acc_d2 : UNSIGNED (2*dwidth+log2n-1 downto 0);

    type states is (S_START, S_ARM, S_READ, S_WAIT, S_DONE);
    signal state : states;

begin

    -- jitter measurement core
    core_inst: jitter_core Generic Map (ro0length, ro1length, cntwidth) Port Map (ro_enable, core_reset, arm, k, fin, cnt);

    -- synchronize the end-of-window flag from the RO0 domain
    fin_sync: sync2 Port Map (clk, rst, fin, fin_s);

	-- fsm process
    fsm: process(clk)
        variable counter : INTEGER range 0 to timeout+2;
        variable meascounter : INTEGER range 0 to 2**log2n;
        variable d : SIGNED (cntwidth-1 downto 0);
        variable dabs : UNSIGNED (dwidth-1 downto 0);
    begin
        if rising_edge(clk) then
            if (rst = '1') then

                ro_enable       <= '0';
                core_reset      <= '1';
                arm             <= '0';

                counter         := 0;
                meascounter     := 0;

                c0              <= (others => '0');
                acc_d           <= (others => '0');
                acc_d2          <= (others => '0');
                ovf             <= '0';
                fail            <= '0';
                done            <= '0';

                state           <= S_START;

            else
                if (en = '1') then
                    case state is

                        when S_START        =>  ro_enable           <= '1';
                                                core_reset          <= '1';
                                                arm                 <= '0';
                                                if (counter = 2) then
                                                    counter         := 0;
                                                    state           <= S_ARM;
                                                else
                                                    counter         := counter + 1;
                                                end if;

                        when S_ARM          =>  core_reset          <= '0';
                                                arm                 <= '1';
                                                if (fin_s = '1') then
                                                    counter         := 0;
                                                    state           <= S_READ;
                                                elsif (counter = timeout) then
                                                    fail            <= '1';
                                                    counter         := 0;
                                                    state           <= S_START;
                                                else
                                                    counter         := counter + 1;
                                                end if;

                        when S_READ         =>  if (meascounter = 0) then
                                                    c0              <= UNSIGNED(cnt);
                                                else
                                                    d               := SIGNED(UNSIGNED(cnt) - c0);
                                                    if (d > dmax or d < -dmax) then
                                                        ovf         <= '1';
                                                    else
                                                        dabs        := UNSIGNED(RESIZE(ABS(d), dwidth));
                                                        acc_d       <= acc_d + RESIZE(d, dwidth+log2n);
                                                        acc_d2      <= acc_d2 + RESIZE(dabs*dabs, 2*dwidth+log2n);
                                                    end if;
                                                end if;
                                                meascounter         := meascounter + 1;
                                                core_reset          <= '1';
                                                arm                 <= '0';
                                                state               <= S_WAIT;

                        when S_WAIT         =>  if (fin_s = '0') then
                                                    if (meascounter = 2**log2n) then
                                                        state       <= S_DONE;
                                                    else
                                                        state       <= S_ARM;
                                                    end if;
                                                end if;

                        when S_DONE         =>  ro_enable           <= '0';
                                                arm                 <= '0';
                                                meascounter         := 0;
                                                done                <= '1';

                    end case;
                end if;
            end if;
        end if;
    end process;

    first_cnt <= STD_LOGIC_VECTOR(c0);
    sum_d <= STD_LOGIC_VECTOR(acc_d);
    sum_d2 <= STD_LOGIC_VECTOR(acc_d2);

end Behavioral;
