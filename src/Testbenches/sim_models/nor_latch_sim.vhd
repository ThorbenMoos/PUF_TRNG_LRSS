library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.MATH_REAL.ALL;

entity nor_latch is
    Port ( nor_en_a : in STD_LOGIC;
           nor_en_b : in STD_LOGIC;
           nor_out : out STD_LOGIC;
           nor_out_n : out STD_LOGIC);
end nor_latch;

architecture sim of nor_latch is

    function hash (s : STRING) return INTEGER is
        variable h : INTEGER := 17;
    begin
        for i in s'range loop
            h := (h * 43 + CHARACTER'POS(s(i))) mod 1000003;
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
        constant h : INTEGER := hash(nor_out'PATH_NAME);
        constant p : REAL := bias(h);
        variable s1 : POSITIVE := 1 + h mod 2147483562;
        variable s2 : POSITIVE := 1 + ((h mod 30011) * 6151) mod 2147483398;
        variable u : REAL;
    begin
        loop
            if (nor_en_a = '1' OR nor_en_b = '1') then
                nor_out <= '0';
                nor_out_n <= '0';
                wait until (nor_en_a = '0' AND nor_en_b = '0');
            end if;
            wait for 1 ns;
            uniform(s1, s2, u);
            if (u < p) then
                nor_out <= '1';
                nor_out_n <= '0';
            else
                nor_out <= '0';
                nor_out_n <= '1';
            end if;
            wait until (nor_en_a = '1' OR nor_en_b = '1');
        end loop;
    end process;

end sim;
