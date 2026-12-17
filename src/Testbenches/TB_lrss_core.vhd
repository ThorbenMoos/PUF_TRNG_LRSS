library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity TB_lrss_core is
    Generic (cipher : INTEGER := 0;
             ipm : INTEGER := 1;
             bits : INTEGER := 7;
             d : INTEGER := 3);
end TB_lrss_core;

architecture Behavioral of TB_lrss_core is

    component lrss_core is
        Generic (cipher : INTEGER := 0;
                 ipm : INTEGER := 0;
                 bits : INTEGER := 7;
                 d : INTEGER := 2);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               read_inpt : in STD_LOGIC;
               prng_rst : in STD_LOGIC;
               prng_en : in STD_LOGIC;
               plaintext : in STD_LOGIC_VECTOR (4*d*bits-1 downto 0);
               key : in STD_LOGIC_VECTOR (4*d*bits-1 downto 0);
               seed : in STD_LOGIC_VECTOR (319 downto 0);
               ciphertext : out STD_LOGIC_VECTOR (4*d*bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    type four_words is array (0 to 3) of NATURAL;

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

    function expected (c : INTEGER; n : INTEGER) return UNSIGNED is
    begin
        if (c = 0) then
            if (n = 13) then return x"7C650D2687000"; else return x"FC1CB8E"; end if;
        else
            if (n = 13) then return x"F83C73AE7C4D2"; else return x"BB7D215"; end if;
        end if;
    end function;

    function irr_poly (n : INTEGER) return UNSIGNED is
    begin
        if (n = 13) then return x"201B"; else return x"0083"; end if;
    end function;

    constant modulus : NATURAL := 2**bits-1;

    -- field operations (c = 0: GF(2^bits-1), c = 1: GF(2^bits))
    function fmul (a, b : UNSIGNED(bits-1 downto 0)) return UNSIGNED is
        variable term, res : UNSIGNED(bits-1 downto 0);
        variable poly : UNSIGNED(15 downto 0);
    begin
        if (cipher = 0) then
            return to_unsigned((to_integer(a) * to_integer(b)) mod modulus, bits);
        else
            poly := irr_poly(bits);
            term := a;
            res := (others => '0');
            for i in 0 to bits-1 loop
                if (b(i) = '1') then
                    res := res XOR term;
                end if;
                if (term(bits-1) = '1') then
                    term := shift_left(term, 1) XOR poly(bits-1 downto 0);
                else
                    term := shift_left(term, 1);
                end if;
            end loop;
            return res;
        end if;
    end function;

    function fadd (a, b : UNSIGNED(bits-1 downto 0)) return UNSIGNED is
    begin
        if (cipher = 0) then
            return to_unsigned((to_integer(a) + to_integer(b)) mod modulus, bits);
        else
            return a XOR b;
        end if;
    end function;

    function fsub (a, b : UNSIGNED(bits-1 downto 0)) return UNSIGNED is
    begin
        if (cipher = 0) then
            return to_unsigned((to_integer(a) + modulus - (to_integer(b) mod modulus)) mod modulus, bits);
        else
            return a XOR b;
        end if;
    end function;

    function weight (s : NATURAL) return UNSIGNED is
        variable w : four_words;
    begin
        w := weights(bits);
        if (ipm = 0) then
            return to_unsigned(1, bits);
        else
            return to_unsigned(w(s), bits);
        end if;
    end function;

    -- inverse of weight(0) by exhaustive search
    function inv_weight0 return UNSIGNED is
        variable x : UNSIGNED(bits-1 downto 0);
    begin
        for i in 1 to 2**bits-1 loop
            x := to_unsigned(i, bits);
            if (fmul(x, weight(0)) = to_unsigned(1, bits)) then
                return x;
            end if;
        end loop;
        return to_unsigned(0, bits);
    end function;

    function combine (enc : UNSIGNED(d*bits-1 downto 0)) return UNSIGNED is
        variable total : UNSIGNED(bits-1 downto 0) := (others => '0');
    begin
        for s in 0 to d-1 loop
            total := fadd(total, fmul(enc((s+1)*bits-1 downto s*bits), weight(s)));
        end loop;
        return total;
    end function;

    function split (value : NATURAL; seed : NATURAL) return UNSIGNED is
        variable enc : UNSIGNED(d*bits-1 downto 0) := (others => '0');
        variable sample : NATURAL := seed;
    begin
        for s in 1 to d-1 loop
            sample := (17*sample + 3) mod (2**bits-1);
            enc((s+1)*bits-1 downto s*bits) := to_unsigned(sample, bits);
        end loop;
        enc(bits-1 downto 0) := fmul(fsub(to_unsigned(value, bits), combine(enc)), inv_weight0);
        return enc;
    end function;

    signal clk : STD_LOGIC := '0';
    signal finished : BOOLEAN := FALSE;
    signal rst, read_inpt, prng_rst, prng_en, done : STD_LOGIC;
    signal plaintext, key, ciphertext : STD_LOGIC_VECTOR (4*d*bits-1 downto 0);
    signal seed : STD_LOGIC_VECTOR (319 downto 0);
    constant clk_period : TIME := 10 ns;

begin

    clk <= NOT clk after clk_period/2 when (NOT finished) else clk;

    UUT: lrss_core Generic Map (cipher, ipm, bits, d) Port Map (clk, rst, read_inpt, prng_rst, prng_en, plaintext, key, seed, ciphertext, done);

    WORDS: for w in 0 to 3 generate
        plaintext((4-w)*d*bits-1 downto (3-w)*d*bits) <= std_logic_vector(split(pt_words(bits)(w), 17+w));
        key((4-w)*d*bits-1 downto (3-w)*d*bits) <= std_logic_vector(split(key_words(bits)(w), 43+w));
    end generate;
    SEEDGEN: for i in 0 to 39 generate
        seed(8*i+7 downto 8*i) <= std_logic_vector(to_unsigned((i*37 + 11*cipher + 5*ipm + 3*bits + d) mod 256, 8));
    end generate;

    stim: process
        variable clear : UNSIGNED(4*bits-1 downto 0);
        variable cycles : INTEGER;
    begin
        rst <= '1';
        read_inpt <= '1';
        prng_rst <= '1';
        prng_en <= '0';
        wait for 5*clk_period;
        wait until falling_edge(clk);
        rst <= '0';
        read_inpt <= '0';
        prng_rst <= '0';
        prng_en <= '1';
        cycles := 0;
        while (done /= '1' AND cycles < 1000) loop
            wait until falling_edge(clk);
            cycles := cycles + 1;
        end loop;
        for w in 0 to 3 loop
            clear((4-w)*bits-1 downto (3-w)*bits) := combine(unsigned(ciphertext((4-w)*d*bits-1 downto (3-w)*d*bits)));
        end loop;
        if (done = '1' AND clear = expected(cipher, bits)) then
            report "PASS cipher=" & INTEGER'IMAGE(cipher) & " ipm=" & INTEGER'IMAGE(ipm) & " bits=" & INTEGER'IMAGE(bits) & " d=" & INTEGER'IMAGE(d) & " (" & INTEGER'IMAGE(cycles) & " cycles)";
        else
            report "FAIL cipher=" & INTEGER'IMAGE(cipher) & " ipm=" & INTEGER'IMAGE(ipm) & " bits=" & INTEGER'IMAGE(bits) & " d=" & INTEGER'IMAGE(d) severity failure;
        end if;
        finished <= TRUE;
        wait;
    end process;

end Behavioral;
