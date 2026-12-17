library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.MATH_REAL.ALL;

entity ringoscillator is
    Generic (size : INTEGER := 1);
    Port ( ro_en : in STD_LOGIC;
           ro_out : out STD_LOGIC);
end ringoscillator;

architecture sim of ringoscillator is

    constant t_stage : REAL := 80.0e-12;
    constant sigma   : REAL := 15.0e-12;

    function hash (s : STRING) return INTEGER is
        variable h : INTEGER := 7;
    begin
        for i in s'range loop
            h := (h * 31 + CHARACTER'POS(s(i))) mod 1000003;
        end loop;
        return h;
    end function;

begin

    osc: process
        constant h : INTEGER := hash(ro_out'PATH_NAME);
        constant mism : REAL := (REAL(h mod 2001) - 1000.0) / 1000.0 * 0.01;
        constant half : REAL := REAL(size) * t_stage * (1.0 + mism);
        variable s1 : POSITIVE := 1 + h mod 2147483562;
        variable s2 : POSITIVE := 1 + ((h mod 50000) * 7919) mod 2147483398;
        variable u1, u2, g, t : REAL;
        variable level : STD_LOGIC;
    begin
        ro_out <= '1';
        level := '1';
        loop
            if (ro_en /= '1') then
                ro_out <= '1';
                level := '1';
                wait until ro_en = '1';
            end if;
            uniform(s1, s2, u1);
            uniform(s1, s2, u2);
            if (u1 < 1.0e-12) then
                u1 := 1.0e-12;
            end if;
            g := sqrt(-2.0 * log(u1)) * cos(MATH_2_PI * u2);
            t := half + sigma * g;
            if (t < 1.0e-12) then
                t := 1.0e-12;
            end if;
            wait on ro_en for INTEGER(t * 1.0e15) * 1 fs;
            if (ro_en = '1') then
                level := NOT level;
                ro_out <= level;
            end if;
        end loop;
    end process;

end sim;
