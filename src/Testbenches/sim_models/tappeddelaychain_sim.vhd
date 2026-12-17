library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tappeddelaychain is
    Port ( ro1_out : in STD_LOGIC;
           ro2_out : in STD_LOGIC;
           rst : in STD_LOGIC;
           en : in STD_LOGIC;
           stage : out STD_LOGIC_VECTOR (2 downto 0));
end tappeddelaychain;

architecture sim of tappeddelaychain is

    signal stage_reg : STD_LOGIC_VECTOR (4 downto 0);

begin

    stage_reg(0) <= ro1_out;
    genb: for i in 0 to 3 generate
        stage_reg(i+1) <= stage_reg(i) after 180 ps;
    end generate;

    regpro: process(ro2_out, rst)
    begin
        if (rst = '1') then
            stage <= (others => '0');
        elsif (rising_edge(ro2_out)) then
            if (en = '1') then
                stage <= stage_reg(3 downto 1);
            end if;
        end if;
    end process;

end sim;
