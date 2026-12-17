library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tero_trng is
    Generic (bits : INTEGER := 128;
             cycles1 : INTEGER := 5;
             cycles2 : INTEGER := 50;
             cntwidth : INTEGER := 8;
             factor : INTEGER := 1);
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           en : in STD_LOGIC;
           outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
           last_cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0);
           fail : out STD_LOGIC;
           done : out STD_LOGIC);
end tero_trng;

architecture Behavioral of tero_trng is

    component tero_core is
        Generic (cntwidth : INTEGER := 8);
        Port ( ctrl : in STD_LOGIC;
               cnt_rst : in STD_LOGIC;
               cnt_en : in STD_LOGIC;
               cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0));
    end component;

    signal tero_ctrl, cnt_rst, cnt_en : STD_LOGIC;
    signal cnt : STD_LOGIC_VECTOR (cntwidth-1 downto 0);
    signal raw_outpt : STD_LOGIC_VECTOR (factor*bits-1 downto 0);
    signal raw_outpt_t : STD_LOGIC_VECTOR ((factor-1)*bits-1 downto 0);

    type states is (S_START, S_OSC, S_FREEZE, S_SAMPLE, S_DONE);
    signal state : states;

begin

    -- tero core
    core_inst: tero_core Generic Map (cntwidth) Port Map (tero_ctrl, cnt_rst, cnt_en, cnt);

	-- fsm process
    fsm: process(clk)
        variable counter : INTEGER range 0 to (cycles1+cycles2+2);
        variable bitcounter : INTEGER range 0 to (factor*bits);
    begin
        if rising_edge(clk) then
            if (rst = '1') then

                tero_ctrl       <= '0';
                cnt_rst         <= '1';
                cnt_en          <= '0';

                counter         := 0;
                bitcounter      := 0;

                raw_outpt       <= (others => '0');
                last_cnt        <= (others => '0');
                fail            <= '0';
                done            <= '0';

                state           <= S_START;

            else
                if (en = '1') then
                    case state is

                        when S_START        =>  tero_ctrl           <= '0';
                                                cnt_rst             <= '1';
                                                cnt_en              <= '0';
                                                counter             := counter + 1;
                                                if (counter >= cycles1) then
                                                    counter         := 0;
                                                    state           <= S_OSC;
                                                end if;

                        when S_OSC          =>  tero_ctrl           <= '1';
                                                cnt_rst             <= '0';
                                                cnt_en              <= '1';
                                                counter             := counter + 1;
                                                if (counter >= cycles2) then
                                                    counter         := 0;
                                                    state           <= S_FREEZE;
                                                end if;

                        when S_FREEZE       =>  cnt_en              <= '0';
                                                counter             := counter + 1;
                                                if (counter = 2) then
                                                    counter         := 0;
                                                    state           <= S_SAMPLE;
                                                end if;

                        when S_SAMPLE       =>  raw_outpt(bitcounter) <= cnt(0);
                                                last_cnt            <= cnt;
                                                if (UNSIGNED(cnt) = 0) then
                                                    fail            <= '1';
                                                end if;
                                                bitcounter          := bitcounter + 1;
                                                if (bitcounter = (factor*bits)) then
                                                    state           <= S_DONE;
                                                else
                                                    state           <= S_START;
                                                end if;

                        when S_DONE         =>  tero_ctrl           <= '0';
                                                bitcounter          := 0;
                                                done                <= '1';

                    end case;
                end if;
            end if;
        end if;
    end process;

    com_se11: if (factor = 1) generate
        outpt <= raw_outpt;
    end generate;
    com_se1n: if (factor > 1) generate
        -- combine multiple consecutive raw output bits into one output bit
        gen: for i in 0 to bits-1 generate
            raw_outpt_t((factor-1)*i) <= raw_outpt(factor*i) XOR raw_outpt(factor*i+1);
            com: for j in 0 to factor-3 generate
                raw_outpt_t((factor-1)*i+j+1) <= raw_outpt_t((factor-1)*i+j) XOR raw_outpt(factor*i+j+2);
            end generate;
            outpt(i) <= raw_outpt_t((factor-1)*(i+1)-1);
        end generate;
    end generate;

end Behavioral;
