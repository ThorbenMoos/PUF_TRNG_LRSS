library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity TB_PUF_TRNG_LRSS is
end TB_PUF_TRNG_LRSS;

architecture Behavioral of TB_PUF_TRNG_LRSS is

    component PUF_TRNG_LRSS is
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               read : in STD_LOGIC;
               write : in STD_LOGIC;
               address : in STD_LOGIC_VECTOR (2 downto 0);
               data_in : in STD_LOGIC_VECTOR (15 downto 0);
               data_out : out STD_LOGIC_VECTOR (30 downto 0);
               trigger : out STD_LOGIC);
    end component;

    constant clk_period : TIME := 20 ns;
    signal clk : STD_LOGIC := '0';
    signal finished : BOOLEAN := FALSE;
    signal rst, rd, wr, trigger : STD_LOGIC := '0';
    signal address : STD_LOGIC_VECTOR (2 downto 0) := "000";
    signal data_in : STD_LOGIC_VECTOR (15 downto 0) := (others => '0');
    signal data_out : STD_LOGIC_VECTOR (30 downto 0);
    signal trigger_cycles : NATURAL := 0;

    constant A_CONFIG : STD_LOGIC_VECTOR (2 downto 0) := "000";
    constant A_PARAM : STD_LOGIC_VECTOR (2 downto 0) := "001";
    constant A_PLAINTEXT : STD_LOGIC_VECTOR (2 downto 0) := "010";
    constant A_KEY : STD_LOGIC_VECTOR (2 downto 0) := "011";
    constant A_STATUS : STD_LOGIC_VECTOR (2 downto 0) := "100";
    constant A_RESULT : STD_LOGIC_VECTOR (2 downto 0) := "101";
    constant A_SEED : STD_LOGIC_VECTOR (2 downto 0) := "110";
    constant A_INFO : STD_LOGIC_VECTOR (2 downto 0) := "111";

    subtype result_t is STD_LOGIC_VECTOR (31*16-1 downto 0);
    type four_words is array (0 to 3) of NATURAL;

    -- cipher cores 8..27: (cipher, ipm, bits, d)
    type int_array is array (8 to 27) of INTEGER;
    constant c_cipher : int_array := (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1);
    constant c_ipm : int_array := (0, 0, 1, 0, 1, 0, 1, 0, 0, 1, 0, 0, 1, 0, 1, 0, 1, 0, 0, 1);
    constant c_bits : int_array := (7, 7, 7, 7, 7, 7, 7, 13, 13, 13, 7, 7, 7, 7, 7, 7, 7, 13, 13, 13);
    constant c_d : int_array := (1, 2, 2, 3, 3, 4, 4, 1, 2, 2, 1, 2, 2, 3, 3, 4, 4, 1, 2, 2);

    -- reference vectors (word 0 first)
    function pt_words (n : INTEGER) return four_words is
    begin
        if (n = 13) then return (8190, 4096, 2730, 17); else return (126, 64, 42, 17); end if;
    end function;

    function key_words (n : INTEGER) return four_words is
    begin
        if (n = 13) then return (6143, 11, 1638, 8189); else return (95, 11, 25, 125); end if;
    end function;

    function weights (n : INTEGER) return four_words is
    begin
        if (n = 13) then return (518, 2979, 3336, 6106); else return (123, 97, 68, 15); end if;
    end function;

    function expected (c : INTEGER; n : INTEGER) return STD_LOGIC_VECTOR is
        variable r : STD_LOGIC_VECTOR (51 downto 0);
    begin
        if (c = 0) then
            if (n = 13) then r := x"7C650D2687000"; else r := x"000000" & x"FC1CB8E"; end if;
        else
            if (n = 13) then r := x"F83C73AE7C4D2"; else r := x"000000" & x"BB7D215"; end if;
        end if;
        return r;
    end function;

    -- field arithmetic on naturals: c = 0 GF(2^n-1), c = 1 GF(2^n)
    function fmul (c, n, a, b : NATURAL) return NATURAL is
        variable term, res, poly : UNSIGNED (15 downto 0);
        variable bb : UNSIGNED (15 downto 0);
    begin
        if (c = 0) then
            return (a * b) mod (2**n - 1);
        end if;
        if (n = 13) then poly := x"201B"; else poly := x"0083"; end if;
        term := to_unsigned(a, 16);
        bb := to_unsigned(b, 16);
        res := (others => '0');
        for i in 0 to n-1 loop
            if (bb(i) = '1') then
                res := res XOR term;
            end if;
            term := shift_left(term, 1);
            if (term(n) = '1') then
                term := term XOR poly;
            end if;
        end loop;
        return to_integer(res);
    end function;

    function fadd (c, n, a, b : NATURAL) return NATURAL is
    begin
        if (c = 0) then
            return (a + b) mod (2**n - 1);
        else
            return to_integer(to_unsigned(a, 16) XOR to_unsigned(b, 16));
        end if;
    end function;

    function fsub (c, n, a, b : NATURAL) return NATURAL is
    begin
        if (c = 0) then
            return (a + (2**n - 1) - (b mod (2**n - 1))) mod (2**n - 1);
        else
            return to_integer(to_unsigned(a, 16) XOR to_unsigned(b, 16));
        end if;
    end function;

    function weight (ipm, n, s : NATURAL) return NATURAL is
        variable w : four_words;
    begin
        w := weights(n);
        if (ipm = 0) then
            return 1;
        else
            return w(s);
        end if;
    end function;

    function finv (c, n, a : NATURAL) return NATURAL is
    begin
        for x in 1 to 2**n - 1 loop
            if (fmul(c, n, x, a) = 1) then
                return x;
            end if;
        end loop;
        return 0;
    end function;

    -- encode the four words of a block into d shares each
    function encode (c, ipm, n, d : NATURAL; words : four_words; seed : NATURAL) return STD_LOGIC_VECTOR is
        variable v : STD_LOGIC_VECTOR (111 downto 0) := (others => '0');
        variable sample, total, first, lo : NATURAL;
        variable sh : four_words;
    begin
        for w in 0 to 3 loop
            sample := seed + 7*w;
            total := 0;
            for s in 1 to d-1 loop
                sample := (17*sample + 3) mod (2**n - 1);
                sh(s) := sample;
                total := fadd(c, n, total, fmul(c, n, sample, weight(ipm, n, s)));
            end loop;
            first := fmul(c, n, fsub(c, n, words(w), total), finv(c, n, weight(ipm, n, 0)));
            sh(0) := first;
            lo := (3-w)*d*n;
            for s in 0 to d-1 loop
                v(lo+(s+1)*n-1 downto lo+s*n) := std_logic_vector(to_unsigned(sh(s), n));
            end loop;
        end loop;
        return v;
    end function;

    function decode (c, ipm, n, d : NATURAL; v : STD_LOGIC_VECTOR) return STD_LOGIC_VECTOR is
        variable clear : STD_LOGIC_VECTOR (51 downto 0) := (others => '0');
        variable total, lo : NATURAL;
    begin
        for w in 0 to 3 loop
            total := 0;
            lo := (3-w)*d*n;
            for s in 0 to d-1 loop
                total := fadd(c, n, total, fmul(c, n, to_integer(unsigned(v(lo+(s+1)*n-1 downto lo+s*n))), weight(ipm, n, s)));
            end loop;
            clear((4-w)*n-1 downto (3-w)*n) := std_logic_vector(to_unsigned(total, n));
        end loop;
        return clear;
    end function;

    function ones (v : STD_LOGIC_VECTOR) return NATURAL is
        variable n : NATURAL := 0;
    begin
        for i in v'range loop
            if (v(i) = '1') then
                n := n + 1;
            end if;
        end loop;
        return n;
    end function;

    function hex (v : STD_LOGIC_VECTOR) return STRING is
        constant digits : STRING (1 to 16) := "0123456789ABCDEF";
        constant n : NATURAL := (v'length + 3) / 4;
        variable x : STD_LOGIC_VECTOR (4*n-1 downto 0) := (others => '0');
        variable s : STRING (1 to n);
    begin
        x(v'length-1 downto 0) := v;
        for i in 0 to n-1 loop
            s(n-i) := digits(to_integer(unsigned(x(4*i+3 downto 4*i))) + 1);
        end loop;
        return s;
    end function;

begin

    clk <= NOT clk after clk_period/2 when (NOT finished) else clk;

    UUT: PUF_TRNG_LRSS Port Map (clk, rst, rd, wr, address, data_in, data_out, trigger);

    trig_count: process(clk)
    begin
        if rising_edge(clk) then
            if (trigger = '1') then
                trigger_cycles <= trigger_cycles + 1;
            end if;
        end if;
    end process;

    stim: process

        variable errors : NATURAL := 0;
        variable res, res2 : result_t;
        variable nwords, nbits, t0 : NATURAL;
        variable pt, key : STD_LOGIC_VECTOR (111 downto 0);
        variable seed : STD_LOGIC_VECTOR (319 downto 0);
        variable clear : STD_LOGIC_VECTOR (51 downto 0);
        variable c, ipm, n, d : NATURAL;
        variable mean, var : REAL;

        procedure put (a : STD_LOGIC_VECTOR (2 downto 0); v : STD_LOGIC_VECTOR (15 downto 0)) is
        begin
            address <= a;
            data_in <= v;
            wr <= '1';
            wait until falling_edge(clk);
            wr <= '0';
        end procedure;

        procedure get (a : STD_LOGIC_VECTOR (2 downto 0); v : out STD_LOGIC_VECTOR (30 downto 0)) is
        begin
            address <= a;
            rd <= '1';
            wait for clk_period/4;
            v := data_out;
            wait until falling_edge(clk);
            rd <= '0';
        end procedure;

        procedure config (core : NATURAL; contr_rst, contr_en, trig : STD_LOGIC) is
        begin
            put(A_CONFIG, "00000000" & contr_rst & contr_en & trig & std_logic_vector(to_unsigned(core, 5)));
        end procedure;

        procedure run (core : NATURAL; param : NATURAL; timeout : TIME; r : out result_t; words : out NATURAL) is
            variable w : STD_LOGIC_VECTOR (30 downto 0);
            variable t_end : TIME;
        begin
            config(core, '1', '0', '1');
            put(A_PARAM, std_logic_vector(to_unsigned(param, 16)));
            config(core, '0', '1', '1');
            t_end := now + timeout;
            loop
                get(A_STATUS, w);
                exit when (w(30) = '1') OR (now > t_end);
                wait for 50*clk_period;
                wait until falling_edge(clk);
            end loop;
            if (w(30) /= '1') then
                report "core " & INTEGER'IMAGE(core) & ": timeout" severity error;
                errors := errors + 1;
            end if;
            if (w(29) = '1') then
                report "core " & INTEGER'IMAGE(core) & ": fail flag set" severity warning;
            end if;
            get(A_INFO, w);
            words := to_integer(unsigned(w(14 downto 10)));
            r := (others => '0');
            for i in to_integer(unsigned(w(14 downto 10)))-1 downto 0 loop
                get(A_RESULT, w);
                r(31*i+30 downto 31*i) := w;
            end loop;
        end procedure;

    begin

        rst <= '1';
        wait for 5*clk_period;
        wait until falling_edge(clk);
        rst <= '0';
        wait until falling_edge(clk);

        ------------------------------------------------------------------
        -- LRSS cipher cores
        ------------------------------------------------------------------
        for core in 8 to 27 loop
            c := c_cipher(core);
            ipm := c_ipm(core);
            n := c_bits(core);
            d := c_d(core);
            pt := encode(c, ipm, n, d, pt_words(n), 17 + core);
            key := encode(c, ipm, n, d, key_words(n), 43 + core);
            for i in 0 to 39 loop
                seed(8*i+7 downto 8*i) := std_logic_vector(to_unsigned((i*101 + core*13) mod 256, 8));
            end loop;
            config(core, '1', '0', '1');
            for i in 19 downto 0 loop
                put(A_SEED, seed(16*i+15 downto 16*i));
            end loop;
            for i in 6 downto 0 loop
                put(A_KEY, key(16*i+15 downto 16*i));
                put(A_PLAINTEXT, pt(16*i+15 downto 16*i));
            end loop;
            t0 := trigger_cycles;
            run(core, 0, 100 us, res, nwords);
            clear := decode(c, ipm, n, d, res(4*d*n-1 downto 0));
            if (clear(4*n-1 downto 0) = expected(c, n)(4*n-1 downto 0)) then
                report "PASS core " & INTEGER'IMAGE(core) & " (cipher " & INTEGER'IMAGE(c) & ", ipm " & INTEGER'IMAGE(ipm) &
                       ", " & INTEGER'IMAGE(n) & " bit, d = " & INTEGER'IMAGE(d) & "): ciphertext " & hex(clear(4*n-1 downto 0)) &
                       ", " & INTEGER'IMAGE(nwords) & " words, trigger " & INTEGER'IMAGE(trigger_cycles - t0) & " cycles";
            else
                report "FAIL core " & INTEGER'IMAGE(core) & ": got " & hex(clear(4*n-1 downto 0)) severity error;
                errors := errors + 1;
            end if;
        end loop;

        ------------------------------------------------------------------
        -- PUF group: all PUFs twice, then the NAND latch PUF alone
        ------------------------------------------------------------------
        run(0, 255, 20 ms, res, nwords);
        run(0, 255, 20 ms, res2, nwords);
        report "PUF group (" & INTEGER'IMAGE(nwords) & " words): " & hex(res(351 downto 0));
        report "PUF group: HW " & INTEGER'IMAGE(ones(res(351 downto 0))) & " / 352, HD between two runs " &
               INTEGER'IMAGE(ones(res(351 downto 0) XOR res2(351 downto 0)));
        if (ones(res(351 downto 0)) < 50) OR (ones(res(351 downto 0) XOR res2(351 downto 0)) > 60) then
            report "FAIL PUF group" severity error;
            errors := errors + 1;
        end if;
        run(0, 4, 1 ms, res2, nwords);
        if (res2(351 downto 128) /= (351 downto 128 => '0')) OR (res2(63 downto 0) /= (63 downto 0 => '0')) OR (ones(res2(127 downto 64)) = 0) then
            report "FAIL PUF enable mask" severity error;
            errors := errors + 1;
        else
            report "PASS PUF enable mask (NAND latch PUF only, HD to the first run " & INTEGER'IMAGE(ones(res(127 downto 64) XOR res2(127 downto 64))) & " / 64)";
        end if;

        ------------------------------------------------------------------
        -- TRNG group
        ------------------------------------------------------------------
        run(1, 127, 20 ms, res, nwords);
        report "TRNG group (" & INTEGER'IMAGE(nwords) & " words): ES1 " & hex(res(63 downto 0)) & " ES2 " & hex(res(127 downto 64)) &
               " ERO1 " & hex(res(191 downto 128)) & " ERO2 " & hex(res(255 downto 192)) & " COSO1 " & hex(res(319 downto 256)) &
               " COSO2 " & hex(res(383 downto 320)) & " TERO " & hex(res(447 downto 384));
        report "TRNG group: last counts COSO1 " & INTEGER'IMAGE(to_integer(unsigned(res(463 downto 448)))) & ", COSO2 " &
               INTEGER'IMAGE(to_integer(unsigned(res(479 downto 464)))) & ", TERO " & INTEGER'IMAGE(to_integer(unsigned(res(487 downto 480)))) &
               ", fail flags " & hex(res(494 downto 488));
        for i in 0 to 6 loop
            if (ones(res(64*i+63 downto 64*i)) < 12) OR (ones(res(64*i+63 downto 64*i)) > 52) then
                report "FAIL TRNG " & INTEGER'IMAGE(i) & ": " & INTEGER'IMAGE(ones(res(64*i+63 downto 64*i))) & " ones / 64" severity error;
                errors := errors + 1;
            end if;
        end loop;
        if (res(494 downto 488) /= "0000000") then
            report "FAIL TRNG fail flags" severity error;
            errors := errors + 1;
        end if;

        ------------------------------------------------------------------
        -- Jitter measurement cores (k = 8)
        ------------------------------------------------------------------
        for core in 2 to 5 loop
            run(core, 8, 20 ms, res, nwords);
            mean := REAL(to_integer(signed(res(43 downto 24)))) / 4096.0;
            var := REAL(to_integer(unsigned(res(71 downto 44)))) / 4096.0 - mean*mean;
            report "JIT" & INTEGER'IMAGE(core-2) & ": first count " & INTEGER'IMAGE(to_integer(unsigned(res(23 downto 0)))) &
                   ", mean deviation " & REAL'IMAGE(mean) & ", variance " & REAL'IMAGE(var) & ", ovf " & STD_LOGIC'IMAGE(res(72)) &
                   ", fail " & STD_LOGIC'IMAGE(res(73));
            if (res(73) = '1') OR (to_integer(unsigned(res(23 downto 0))) = 0) then
                report "FAIL JIT" & INTEGER'IMAGE(core-2) severity error;
                errors := errors + 1;
            end if;
        end loop;

        if (errors = 0) then
            report "SUCCESS";
        else
            report "FAILURE: " & INTEGER'IMAGE(errors) & " error(s)" severity failure;
        end if;
        finished <= TRUE;
        wait;
    end process;

end Behavioral;
