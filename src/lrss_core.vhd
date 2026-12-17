library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity lrss_core is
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
end lrss_core;

architecture Behavioral of lrss_core is

    component mid_pSquare_2_dSHARES is
        Generic (bits : INTEGER := 31;
                 d : INTEGER := 1);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               read_inpt : in STD_LOGIC;
               plaintext : in UNSIGNED (4*d*bits-1 downto 0);
               key : in UNSIGNED (4*d*bits-1 downto 0);
               fresh_randomness : in UNSIGNED (d*(d-1)*bits-1 downto 0);
               ciphertext : out UNSIGNED (4*d*bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component mid_pSquare_2_dSHARES_IPM is
        Generic (bits : INTEGER := 7;
                 d : INTEGER := 2);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               read_inpt : in STD_LOGIC;
               coefficients : in UNSIGNED (d*bits-1 downto 0);
               coef0_inverse : in UNSIGNED (bits-1 downto 0);
               plaintext : in UNSIGNED (4*d*bits-1 downto 0);
               key : in UNSIGNED (4*d*bits-1 downto 0);
               fresh_randomness : in UNSIGNED (d*(d-1)*bits-1 downto 0);
               ciphertext : out UNSIGNED (4*d*bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component mid_2Cube_dSHARES is
        Generic (bits : INTEGER := 31;
                 d : INTEGER := 3;
                 irr_poly : UNSIGNED (31 downto 0) := x"80000009");
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               read_inpt : in STD_LOGIC;
               plaintext : in UNSIGNED (4*d*bits-1 downto 0);
               key : in UNSIGNED (4*d*bits-1 downto 0);
               fresh_randomness : in UNSIGNED (d*(d-1)*bits-1 downto 0);
               ciphertext : out UNSIGNED (4*d*bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component mid_2Cube_dSHARES_IPM is
        Generic (bits : INTEGER := 31;
                 d : INTEGER := 3;
                 irr_poly : UNSIGNED (31 downto 0) := x"80000009");
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               read_inpt : in STD_LOGIC;
               coefficients : in UNSIGNED (d*bits-1 downto 0);
               coef0_inverse : in UNSIGNED (bits-1 downto 0);
               plaintext : in UNSIGNED (4*d*bits-1 downto 0);
               key : in UNSIGNED (4*d*bits-1 downto 0);
               fresh_randomness : in UNSIGNED (d*(d-1)*bits-1 downto 0);
               ciphertext : out UNSIGNED (4*d*bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component PriviumLight is
        Generic (bits : INTEGER := 7;
                 output_words : INTEGER := 12);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               seed : in UNSIGNED (24*bits-1 downto 0);
               stream_out : out UNSIGNED (bits*output_words-1 downto 0));
    end component;

    component Bivium is
        Generic (output_bits : INTEGER := 64);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               seed : in UNSIGNED (167 downto 0);
               stream_out : out UNSIGNED (output_bits-1 downto 0));
    end component;

    -- Irreducible polynomials of the binary fields (x^7+x+1, x^13+x^4+x^3+x+1)
    function irr_poly_of (n : INTEGER) return UNSIGNED is
    begin
        if (n = 13) then
            return x"0000201B";
        else
            return x"00000083";
        end if;
    end function;

    -- Fixed public IP coefficients
    function coefficients_of (n : INTEGER) return UNSIGNED is
    begin
        if (n = 13) then
            return to_unsigned(6106, 13) & to_unsigned(3336, 13) & to_unsigned(2979, 13) & to_unsigned(518, 13);
        else
            return to_unsigned(15, 7) & to_unsigned(68, 7) & to_unsigned(97, 7) & to_unsigned(123, 7);
        end if;
    end function;

    -- Inverse of the coefficient of share 0 in GF(2^n-1) (c = 0) or GF(2^n) (c = 1)
    function coef0_inverse_of (c : INTEGER; n : INTEGER) return UNSIGNED is
    begin
        if (c = 0) then
            if (n = 13) then
                return to_unsigned(3969, n);
            else
                return to_unsigned(95, n);
            end if;
        else
            if (n = 13) then
                return to_unsigned(6055, n);
            else
                return to_unsigned(45, n);
            end if;
        end if;
    end function;

    constant irr_poly : UNSIGNED (31 downto 0) := irr_poly_of(bits);
    constant coefficients : UNSIGNED (4*bits-1 downto 0) := coefficients_of(bits);
    constant coef0_inverse : UNSIGNED (bits-1 downto 0) := coef0_inverse_of(cipher, bits);

    signal pt, k, ct : UNSIGNED (4*d*bits-1 downto 0);
    signal fresh_randomness : UNSIGNED (d*(d-1)*bits-1 downto 0);

begin

    pt <= unsigned(plaintext);
    k <= unsigned(key);
    ciphertext <= std_logic_vector(ct);

    -- mid-pSquare 2.0
    MPS: if (cipher = 0) generate
        AM: if (ipm = 0) generate
            CIPH: mid_pSquare_2_dSHARES Generic Map (bits, d) Port Map (clk, rst, read_inpt, pt, k, fresh_randomness, ct, done);
        end generate;
        IP: if (ipm /= 0) generate
            CIPH: mid_pSquare_2_dSHARES_IPM Generic Map (bits, d) Port Map (clk, rst, read_inpt, coefficients(d*bits-1 downto 0), coef0_inverse, pt, k, fresh_randomness, ct, done);
        end generate;
        RNG: if (d > 1) generate
            PRNG: PriviumLight Generic Map (bits, d*(d-1)) Port Map (clk, prng_rst, prng_en, unsigned(seed(24*bits-1 downto 0)), fresh_randomness);
        end generate;
    end generate;

    -- mid-2Cube
    M2C: if (cipher /= 0) generate
        AM: if (ipm = 0) generate
            CIPH: mid_2Cube_dSHARES Generic Map (bits, d, irr_poly) Port Map (clk, rst, read_inpt, pt, k, fresh_randomness, ct, done);
        end generate;
        IP: if (ipm /= 0) generate
            CIPH: mid_2Cube_dSHARES_IPM Generic Map (bits, d, irr_poly) Port Map (clk, rst, read_inpt, coefficients(d*bits-1 downto 0), coef0_inverse, pt, k, fresh_randomness, ct, done);
        end generate;
        RNG: if (d > 1) generate
            PRNG: Bivium Generic Map (d*(d-1)*bits) Port Map (clk, prng_rst, prng_en, unsigned(seed(167 downto 0)), fresh_randomness);
        end generate;
    end generate;

end Behavioral;
