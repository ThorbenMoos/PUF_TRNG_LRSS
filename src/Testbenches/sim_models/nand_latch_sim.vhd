library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.MATH_REAL.ALL;

entity nand_latch is
    Port ( nl_en_a : in STD_LOGIC;
           nl_en_b : in STD_LOGIC;
           nl_out : out STD_LOGIC;
           nl_out_n : out STD_LOGIC);
end nand_latch;

architecture sim of nand_latch is

    function hash (s : STRING) return INTEGER is
        variable h : INTEGER := 13;
    begin
        for i in s'range loop
            h := (h * 41 + CHARACTER'POS(s(i))) mod 1000003;
        end loop;
        return h;
    end function;

    function bias (h : INTEGER) return REAL is
        variable u : REAL;
    begin
        u := REAL(h mod 1000) / 1000.0;
        if (u < 0.45) then
            return 0.03;
        elsif (u > 0.55) then
            return 0.97;
        else
            return 0.5;
        end if;
    end function;

begin

    model: process
        constant h : INTEGER := hash(nl_out'PATH_NAME);
        constant p : REAL := bias(h);
        variable s1 : POSITIVE := 1 + h mod 2147483562;
        variable s2 : POSITIVE := 1 + ((h mod 30011) * 7919) mod 2147483398;
        variable u : REAL;
    begin
        loop
            if (nl_en_a = '0' OR nl_en_b = '0') then
                nl_out <= '1';
                nl_out_n <= '1';
                wait until (nl_en_a = '1' AND nl_en_b = '1');
            end if;
            wait for 1 ns;
            uniform(s1, s2, u);
            if (u < p) then
                nl_out <= '1';
                nl_out_n <= '0';
            else
                nl_out <= '0';
                nl_out_n <= '1';
            end if;
            wait until (nl_en_a = '0' OR nl_en_b = '0');
        end loop;
    end process;

end sim;
