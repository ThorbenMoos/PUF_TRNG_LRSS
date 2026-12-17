library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity coso_trng is
    Generic (bits : INTEGER := 128;
             ro0length : INTEGER := 1;
             ro1length : INTEGER := 1;
             cntwidth : INTEGER := 16;
             factor : INTEGER := 1;
             timeout : INTEGER := 65535);
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           en : in STD_LOGIC;
           outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
           last_cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0);
           fail : out STD_LOGIC;
           done : out STD_LOGIC);
end coso_trng;

architecture Behavioral of coso_trng is

    component coso_core is
        Generic (ro0length : INTEGER := 1;
                 ro1length : INTEGER := 1;
                 cntwidth : INTEGER := 16);
        Port ( ro_en : in STD_LOGIC;
               rst : in STD_LOGIC;
               ack : in STD_LOGIC;
               req : out STD_LOGIC;
               cs_cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0));
    end component;

    component sync2 is
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               inpt : in STD_LOGIC;
               outpt : out STD_LOGIC);
    end component;

    signal ro_enable, core_reset, ack, req, req_s : STD_LOGIC;
    signal cs_cnt : STD_LOGIC_VECTOR (cntwidth-1 downto 0);
    signal raw_outpt : STD_LOGIC_VECTOR (factor*bits-1 downto 0);
    signal raw_outpt_t : STD_LOGIC_VECTOR ((factor-1)*bits-1 downto 0);

    type states is (S_START, S_REQ, S_ACK, S_DONE);
    signal state : states;

begin

    -- coso core
    core_inst: coso_core Generic Map (ro0length, ro1length, cntwidth) Port Map (ro_enable, core_reset, ack, req, cs_cnt);

    -- synchronize the request from the RO1 domain
    req_sync: sync2 Port Map (clk, rst, req, req_s);

	-- fsm process
    fsm: process(clk)
        variable counter : INTEGER range 0 to timeout+2;
        variable bitcounter : INTEGER range 0 to (factor*bits);
    begin
        if rising_edge(clk) then
            if (rst = '1') then

                ro_enable       <= '0';
                core_reset      <= '1';
                ack             <= '0';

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

                        when S_START        =>  ro_enable           <= '0';
                                                core_reset          <= '1';
                                                ack                 <= '0';
                                                if (counter = 2) then
                                                    counter         := 0;
                                                    state           <= S_REQ;
                                                else
                                                    counter         := counter + 1;
                                                end if;

                        when S_REQ          =>  ro_enable           <= '1';
                                                core_reset          <= '0';
                                                if (req_s = '1') then
                                                    raw_outpt(bitcounter) <= cs_cnt(0);
                                                    last_cnt        <= cs_cnt;
                                                    bitcounter      := bitcounter + 1;
                                                    ack             <= '1';
                                                    counter         := 0;
                                                    state           <= S_ACK;
                                                elsif (counter = timeout) then
                                                    fail            <= '1';
                                                    state           <= S_START;
                                                else
                                                    counter         := counter + 1;
                                                end if;

                        when S_ACK          =>  if (req_s = '0') then
                                                    ack             <= '0';
                                                    counter         := 0;
                                                    if (bitcounter = (factor*bits)) then
                                                        state       <= S_DONE;
                                                    else
                                                        state       <= S_REQ;
                                                    end if;
                                                elsif (counter = timeout) then
                                                    fail            <= '1';
                                                    state           <= S_START;
                                                else
                                                    counter         := counter + 1;
                                                end if;

                        when S_DONE         =>  ro_enable           <= '0';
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
