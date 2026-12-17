library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.MATH_REAL.ALL;

entity butterfly_sym is
    Port ( bf_e_a : in STD_LOGIC;
           bf_setn_a : in STD_LOGIC;
           bf_rn_a : in STD_LOGIC;
           bf_e_b : in STD_LOGIC;
           bf_setn_b : in STD_LOGIC;
           bf_rn_b : in STD_LOGIC;
           bf_out_a : out STD_LOGIC;
           bf_out_b : out STD_LOGIC);
end butterfly_sym;

architecture sim of butterfly_sym is

    function hash (s : STRING) return INTEGER is
        variable h : INTEGER := 19;
    begin
        for i in s'range loop
            h := (h * 47 + CHARACTER'POS(s(i))) mod 1000003;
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
        constant h : INTEGER := hash(bf_out_a'PATH_NAME);
        constant p : REAL := bias(h);
        variable s1 : POSITIVE := 1 + h mod 2147483562;
        variable s2 : POSITIVE := 1 + ((h mod 30011) * 4999) mod 2147483398;
        variable u : REAL;
    begin
        loop
            if (bf_rn_a = '0' OR bf_setn_b = '0') then
                bf_out_a <= '0';
                bf_out_b <= '1';
                wait until (bf_rn_a = '1' AND bf_setn_b = '1');
            end if;
            wait for 2 ns;
            uniform(s1, s2, u);
            if (u < p) then
                bf_out_a <= '1';
                bf_out_b <= '1';
            else
                bf_out_a <= '0';
                bf_out_b <= '0';
            end if;
            wait until (bf_rn_a = '0' OR bf_setn_b = '0');
        end loop;
    end process;

end sim;
