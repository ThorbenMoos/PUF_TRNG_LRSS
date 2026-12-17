library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.MATH_REAL.ALL;

entity tero_cell is
    Port ( tero_ctrl_a : in STD_LOGIC;
           tero_ctrl_b : in STD_LOGIC;
           tero_out_a : out STD_LOGIC;
           tero_out_b : out STD_LOGIC);
end tero_cell;

architecture sim of tero_cell is

    function hash (s : STRING) return INTEGER is
        variable h : INTEGER := 11;
    begin
        for i in s'range loop
            h := (h * 37 + CHARACTER'POS(s(i))) mod 1000003;
        end loop;
        return h;
    end function;

begin

    osc: process
        constant h : INTEGER := hash(tero_out_a'PATH_NAME);
        variable s1 : POSITIVE := 1 + h mod 2147483562;
        variable s2 : POSITIVE := 1 + ((h mod 10000) * 104729) mod 2147483398;
        variable u1, u2, g : REAL;
        variable n : INTEGER;
    begin
        tero_out_a <= '1';
        tero_out_b <= '1';
        loop
            wait until tero_ctrl_a = '1';
            uniform(s1, s2, u1);
            uniform(s1, s2, u2);
            if (u1 < 1.0e-12) then
                u1 := 1.0e-12;
            end if;
            g := sqrt(-2.0 * log(u1)) * cos(MATH_2_PI * u2);
            n := INTEGER(40.0 + 6.0 * g);
            if (n < 1) then
                n := 1;
            end if;
            for i in 1 to n loop
                tero_out_a <= '0';
                tero_out_b <= '1';
                wait for 500 ps;
                exit when tero_ctrl_a = '0';
                tero_out_a <= '1';
                tero_out_b <= '0';
                wait for 500 ps;
                exit when tero_ctrl_a = '0';
            end loop;
            uniform(s1, s2, u1);
            if (tero_ctrl_a = '1') then
                if (u1 < 0.5) then
                    tero_out_a <= '0';
                    tero_out_b <= '1';
                else
                    tero_out_a <= '1';
                    tero_out_b <= '0';
                end if;
                wait until tero_ctrl_a = '0';
            end if;
            tero_out_a <= '1';
            tero_out_b <= '1';
        end loop;
    end process;

end sim;
