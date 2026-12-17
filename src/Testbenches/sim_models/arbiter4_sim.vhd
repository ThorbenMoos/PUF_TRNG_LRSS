library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.MATH_REAL.ALL;

entity arbiter4 is
    Port ( arb_start_a : in STD_LOGIC;
           arb_start_b : in STD_LOGIC;
           arb_sel_a0 : in STD_LOGIC;
           arb_sel_a1 : in STD_LOGIC;
           arb_sel_a2 : in STD_LOGIC;
           arb_sel_a3 : in STD_LOGIC;
           arb_sel_b0 : in STD_LOGIC;
           arb_sel_b1 : in STD_LOGIC;
           arb_sel_b2 : in STD_LOGIC;
           arb_sel_b3 : in STD_LOGIC;
           arb_out_a : out STD_LOGIC;
           arb_out_b : out STD_LOGIC);
end arbiter4;

architecture sim of arbiter4 is

    function hash (s : STRING) return INTEGER is
        variable h : INTEGER := 23;
    begin
        for i in s'range loop
            h := (h * 53 + CHARACTER'POS(s(i))) mod 1000003;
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
        constant h : INTEGER := hash(arb_out_a'PATH_NAME);
        variable s1 : POSITIVE := 1 + h mod 2147483562;
        variable s2 : POSITIVE := 1 + ((h mod 30011) * 3571) mod 2147483398;
        variable u, p : REAL;
        variable c : INTEGER;
    begin
        loop
            if (arb_start_a = '0' OR arb_start_b = '0') then
                arb_out_a <= '1';
                arb_out_b <= '1';
                wait until (arb_start_a = '1' AND arb_start_b = '1');
            end if;
            c := 0;
            if (arb_sel_a0 = '1') then c := c + 1; end if;
            if (arb_sel_a1 = '1') then c := c + 2; end if;
            if (arb_sel_a2 = '1') then c := c + 4; end if;
            if (arb_sel_a3 = '1') then c := c + 8; end if;
            p := bias((h + 7919 * c) mod 1000003);
            wait for 2 ns;
            uniform(s1, s2, u);
            if (u < p) then
                arb_out_a <= '1';
                arb_out_b <= '0';
            else
                arb_out_a <= '0';
                arb_out_b <= '1';
            end if;
            wait until (arb_start_a = '0' OR arb_start_b = '0');
        end loop;
    end process;

end sim;
