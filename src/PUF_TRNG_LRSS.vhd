library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity PUF_TRNG_LRSS is
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           read : in STD_LOGIC;
           write : in STD_LOGIC;
           address : in STD_LOGIC_VECTOR (2 downto 0);
           data_in : in STD_LOGIC_VECTOR (15 downto 0);
           data_out : out STD_LOGIC_VECTOR (30 downto 0);
           trigger : out STD_LOGIC);
end PUF_TRNG_LRSS;

architecture Behavioral of PUF_TRNG_LRSS is

    component FF_srst is
        Generic ( bits : INTEGER := 4);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               inpt : in STD_LOGIC_VECTOR ((bits-1) downto 0);
               outpt : out STD_LOGIC_VECTOR ((bits-1) downto 0));
    end component;

    component FF_serpar_srst is
        Generic ( ser_bits : INTEGER := 4;
                  par_bits : INTEGER := 124);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               sel : in STD_LOGIC;
               ser_inpt : in STD_LOGIC_VECTOR ((ser_bits-1) downto 0);
               par_inpt : in STD_LOGIC_VECTOR ((par_bits-1) downto 0);
               ser_outpt : out STD_LOGIC_VECTOR ((ser_bits-1) downto 0);
               par_outpt : out STD_LOGIC_VECTOR ((par_bits-1) downto 0));
    end component;

    component chip_controller is
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               core_done : in STD_LOGIC;
               core_rst : out STD_LOGIC;
               core_en : out STD_LOGIC;
               read_inpt : out STD_LOGIC;
               prng_rst : out STD_LOGIC;
               prng_en : out STD_LOGIC;
               result_capture : out STD_LOGIC;
               done : out STD_LOGIC;
               trigger : out STD_LOGIC);
    end component;

    component ro_puf is
        Generic (bits : INTEGER := 128;
                 parallel : INTEGER := 32;
                 rolength : INTEGER := 1;
                 cycles : INTEGER := 3000;
                 factor : INTEGER := 3);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component nl_puf is
        Generic (bits : INTEGER := 128;
                 parallel : INTEGER := 32;
                 cycles1 : INTEGER := 5;
                 cycles2 : INTEGER := 500;
                 factor : INTEGER := 3);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component norl_puf is
        Generic (bits : INTEGER := 128;
                 parallel : INTEGER := 32;
                 cycles1 : INTEGER := 5;
                 cycles2 : INTEGER := 500;
                 factor : INTEGER := 3);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component bfs_puf is
        Generic (bits : INTEGER := 128;
                 parallel : INTEGER := 32;
                 cycles1 : INTEGER := 5;
                 cycles2 : INTEGER := 500;
                 factor : INTEGER := 3);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component tero_puf is
        Generic (bits : INTEGER := 128;
                 parallel : INTEGER := 32;
                 cycles1 : INTEGER := 5;
                 cycles2 : INTEGER := 500;
                 factor : INTEGER := 3);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component arb_puf is
        Generic (bits : INTEGER := 128;
                 parallel : INTEGER := 32;
                 cycles1 : INTEGER := 5;
                 cycles2 : INTEGER := 500;
                 challenge : STD_LOGIC_VECTOR (3 downto 0) := "0110";
                 factor : INTEGER := 3);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component es_trng is
        Generic (bits : INTEGER := 128;
                 ro1length : INTEGER := 1;
                 ro2length : INTEGER := 3;
                 factor : INTEGER := 3);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               fail : out STD_LOGIC;
               done : out STD_LOGIC);
    end component;

    component ero_trng is
        Generic (bits : INTEGER := 128;
                 ro1length : INTEGER := 1;
                 ro2length : INTEGER := 3;
                 divider : INTEGER := 1000;
                 factor : INTEGER := 3;
                 timeout : INTEGER := 65535);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               fail : out STD_LOGIC;
               done : out STD_LOGIC);
    end component;

    component coso_trng is
        Generic (bits : INTEGER := 128;
                 ro0length : INTEGER := 1;
                 ro1length : INTEGER := 1;
                 cntwidth : INTEGER := 16;
                 factor : INTEGER := 1;
                 timeout : INTEGER := 65535);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               last_cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0);
               fail : out STD_LOGIC;
               done : out STD_LOGIC);
    end component;

    component tero_trng is
        Generic (bits : INTEGER := 128;
                 cycles1 : INTEGER := 5;
                 cycles2 : INTEGER := 50;
                 cntwidth : INTEGER := 8;
                 factor : INTEGER := 1);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               last_cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0);
               fail : out STD_LOGIC;
               done : out STD_LOGIC);
    end component;

    component jitter_meas is
        Generic (ro0length : INTEGER := 1;
                 ro1length : INTEGER := 3;
                 cntwidth : INTEGER := 24;
                 log2n : INTEGER := 12;
                 dwidth : INTEGER := 8;
                 timeout : INTEGER := 1048575);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               k : in STD_LOGIC_VECTOR (15 downto 0);
               first_cnt : out STD_LOGIC_VECTOR (cntwidth-1 downto 0);
               sum_d : out STD_LOGIC_VECTOR (dwidth+log2n-1 downto 0);
               sum_d2 : out STD_LOGIC_VECTOR (2*dwidth+log2n-1 downto 0);
               ovf : out STD_LOGIC;
               fail : out STD_LOGIC;
               done : out STD_LOGIC);
    end component;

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

    -- Result sizes per core
    constant max_words : INTEGER := 16;
    type int_array is array (0 to 31) of INTEGER;
    constant result_bits : int_array := (352, 495, 74, 74, 74, 74, 0, 0,
                                         28, 56, 56, 84, 84, 112, 112, 52, 104, 104,
                                         28, 56, 56, 84, 84, 112, 112, 52, 104, 104,
                                         0, 0, 0, 0);
    constant result_words : int_array := (12, 16, 3, 3, 3, 3, 1, 1,
                                          1, 2, 2, 3, 3, 4, 4, 2, 4, 4,
                                          1, 2, 2, 3, 3, 4, 4, 2, 4, 4,
                                          1, 1, 1, 1);
    type result_array is array (0 to 31) of STD_LOGIC_VECTOR (31*max_words-1 downto 0);
    signal results : result_array;
    type ct_array is array (8 to 27) of STD_LOGIC_VECTOR (111 downto 0);
    signal ct : ct_array;

    -- Framework
    signal config_enable, param_enable, plaintext_enable, key_enable, seed_enable, status_enable, data_out_enable, info_enable : STD_LOGIC;
    signal config_out : STD_LOGIC_VECTOR (7 downto 0);
    signal param : STD_LOGIC_VECTOR (15 downto 0);
    signal plaintext, key : STD_LOGIC_VECTOR (111 downto 0);
    signal seed : STD_LOGIC_VECTOR (319 downto 0);
    signal contr_rst, contr_en, trigger_active, trigger_select : STD_LOGIC;
    signal core_select : INTEGER range 0 to 31;
    signal sel : STD_LOGIC_VECTOR (31 downto 0);
    signal core_done : STD_LOGIC_VECTOR (31 downto 0);
    signal core_fail, core_ovf : STD_LOGIC_VECTOR (31 downto 0);
    signal sel_done, ctl_rst, ctl_core_rst, ctl_core_en, ctl_read_inpt, ctl_prng_rst, ctl_prng_en, result_capture, contr_done : STD_LOGIC;
    signal data_out_ptr : INTEGER range 0 to max_words-1;
    signal data_out_out, info : STD_LOGIC_VECTOR (30 downto 0);
    signal selected_result : STD_LOGIC_VECTOR (31*max_words-1 downto 0);

    -- PUF group
    signal puf_mask : STD_LOGIC_VECTOR (7 downto 0);
    signal puf_rst, puf_en, puf_done : STD_LOGIC_VECTOR (7 downto 0);
    signal puf_outpt : STD_LOGIC_VECTOR (351 downto 0);

    -- TRNG group
    signal trng_mask : STD_LOGIC_VECTOR (6 downto 0);
    signal trng_rst, trng_en, trng_done, trng_fail : STD_LOGIC_VECTOR (6 downto 0);
    signal trng_outpt : STD_LOGIC_VECTOR (447 downto 0);
    signal coso1_cnt, coso2_cnt : STD_LOGIC_VECTOR (15 downto 0);
    signal tero_cnt : STD_LOGIC_VECTOR (7 downto 0);

    -- Jitter measurement
    type jit_cnt_array is array (2 to 5) of STD_LOGIC_VECTOR (23 downto 0);
    type jit_d_array is array (2 to 5) of STD_LOGIC_VECTOR (19 downto 0);
    type jit_d2_array is array (2 to 5) of STD_LOGIC_VECTOR (27 downto 0);
    signal jit_first_cnt : jit_cnt_array;
    signal jit_sum_d : jit_d_array;
    signal jit_sum_d2 : jit_d2_array;
    signal jit_rst, jit_en : STD_LOGIC_VECTOR (5 downto 2);

    -- Ciphers
    signal ciph_rst, ciph_prng_rst, ciph_prng_en : STD_LOGIC_VECTOR (27 downto 8);

begin

    -- Choose config/IO register by address
    config_enable                       <= '1' when ((address = "000") AND (write = '1')) else '0';
    param_enable                        <= '1' when ((address = "001") AND (write = '1')) else '0';
    plaintext_enable                    <= '1' when ((address = "010") AND (write = '1')) else '0';
    key_enable                          <= '1' when ((address = "011") AND (write = '1')) else '0';
    seed_enable                         <= '1' when ((address = "110") AND (write = '1')) else '0';
    status_enable                       <= '1' when ((address = "100") AND (read = '1')) else '0';
    data_out_enable                     <= '1' when ((address = "101") AND (read = '1')) else '0';
    info_enable                         <= '1' when ((address = "111") AND (read = '1')) else '0';

    -- Config and IO registers
    config_r: FF_srst Generic Map (8) Port Map (clk, rst, config_enable, data_in(7 downto 0), config_out);
    param_r: FF_srst Generic Map (16) Port Map (clk, rst, param_enable, data_in, param);
    plaintext_r: FF_serpar_srst Generic Map (16, 112) Port Map (clk, rst, plaintext_enable, '0', data_in, (others => '0'), open, plaintext);
    key_r: FF_serpar_srst Generic Map (16, 112) Port Map (clk, rst, key_enable, '0', data_in, (others => '0'), open, key);
    seed_r: FF_serpar_srst Generic Map (16, 320) Port Map (clk, rst, seed_enable, '0', data_in, (others => '0'), open, seed);
    contr_rst                           <= config_out(7);
    contr_en                            <= config_out(6);
    trigger_active                      <= config_out(5);
    core_select                         <= to_integer(unsigned(config_out(4 downto 0)));

    -- One-hot core selection
    SEL_DEC: for i in 0 to 31 generate
        sel(i)                          <= '1' when (core_select = i) else '0';
    end generate;

    -- Shared run controller
    ctl_rst                             <= rst OR contr_rst;
    sel_done                            <= core_done(core_select);
    CONTROLLER: chip_controller Port Map (clk, ctl_rst, contr_en, sel_done, ctl_core_rst, ctl_core_en, ctl_read_inpt, ctl_prng_rst, ctl_prng_en, result_capture, contr_done, trigger_select);
    trigger                             <= trigger_active AND trigger_select;

    -- Status, info and result readout
    info                                <= "100110001010010" & '0' & std_logic_vector(to_unsigned(result_words(core_select), 5)) & std_logic_vector(to_unsigned(result_bits(core_select), 10));
    data_out                            <= (contr_done & core_fail(core_select) & core_ovf(core_select) & (27 downto 0 => '0')) when (status_enable = '1') else
                                           data_out_out when (data_out_enable = '1') else
                                           info when (info_enable = '1') else (others => '0');

    data_out_ptr_r: process(clk)
    begin
        if rising_edge(clk) then
            if (rst = '1') then
                data_out_ptr                    <= 0;
            elsif (config_enable = '1') then
                data_out_ptr                    <= result_words(to_integer(unsigned(data_in(4 downto 0))))-1;
            elsif (result_capture = '1') then
                data_out_ptr                    <= result_words(core_select)-1;
            elsif (data_out_enable = '1') then
                if (data_out_ptr = 0) then
                    data_out_ptr                <= result_words(core_select)-1;
                else
                    data_out_ptr                <= data_out_ptr - 1;
                end if;
            end if;
        end if;
    end process;
    selected_result                     <= results(core_select);
    data_out_out                        <= selected_result(31*data_out_ptr+30 downto 31*data_out_ptr);

    ------------------------------------------------------------------------------------------------
    -- i) PUF group (core 0), all enabled instances are evaluated together
    ------------------------------------------------------------------------------------------------
    puf_mask                            <= param(7 downto 0);
    PUF_CTRL: for i in 0 to 7 generate
        puf_rst(i)                      <= ctl_core_rst OR NOT sel(0) OR NOT puf_mask(i);
        puf_en(i)                       <= ctl_core_en AND sel(0) AND puf_mask(i);
    end generate;

    -- Ring oscillator PUFs
    ROPUF1: ro_puf Generic Map (32, 4, 23, 8191, 1) Port Map (clk, puf_rst(0), puf_en(0), puf_outpt(31 downto 0), puf_done(0));
    ROPUF2: ro_puf Generic Map (32, 4, 47, 16383, 1) Port Map (clk, puf_rst(1), puf_en(1), puf_outpt(63 downto 32), puf_done(1));
    -- Point-symmetric latch based PUFs
    NLPUF: nl_puf Generic Map (64, 16, 5, 255, 1) Port Map (clk, puf_rst(2), puf_en(2), puf_outpt(127 downto 64), puf_done(2));
    NORLPUF: norl_puf Generic Map (64, 16, 5, 255, 1) Port Map (clk, puf_rst(3), puf_en(3), puf_outpt(191 downto 128), puf_done(3));
    BFSPUF: bfs_puf Generic Map (64, 16, 5, 255, 1) Port Map (clk, puf_rst(4), puf_en(4), puf_outpt(255 downto 192), puf_done(4));
    -- TERO PUF
    TEROPUF: tero_puf Generic Map (32, 8, 5, 500, 1) Port Map (clk, puf_rst(5), puf_en(5), puf_outpt(287 downto 256), puf_done(5));
    -- 4-stage arbiter PUFs with two different fixed challenges
    ARBPUF1: arb_puf Generic Map (32, 16, 5, 255, "0000", 1) Port Map (clk, puf_rst(6), puf_en(6), puf_outpt(319 downto 288), puf_done(6));
    ARBPUF2: arb_puf Generic Map (32, 16, 5, 255, "1011", 1) Port Map (clk, puf_rst(7), puf_en(7), puf_outpt(351 downto 320), puf_done(7));

    core_done(0)                        <= (puf_done(0) OR NOT puf_mask(0)) AND (puf_done(1) OR NOT puf_mask(1)) AND (puf_done(2) OR NOT puf_mask(2)) AND (puf_done(3) OR NOT puf_mask(3)) AND
                                           (puf_done(4) OR NOT puf_mask(4)) AND (puf_done(5) OR NOT puf_mask(5)) AND (puf_done(6) OR NOT puf_mask(6)) AND (puf_done(7) OR NOT puf_mask(7));
    core_fail(0)                        <= '0';
    core_ovf(0)                         <= '0';
    results(0)                          <= (31*max_words-1 downto 352 => '0') & puf_outpt;

    ------------------------------------------------------------------------------------------------
    -- ii) TRNG group (core 1), all enabled instances are evaluated together
    ------------------------------------------------------------------------------------------------
    trng_mask                           <= param(6 downto 0);
    TRNG_CTRL: for i in 0 to 6 generate
        trng_rst(i)                     <= ctl_core_rst OR NOT sel(1) OR NOT trng_mask(i);
        trng_en(i)                      <= ctl_core_en AND sel(1) AND trng_mask(i);
    end generate;

    -- Edge-sampling TRNGs
    ESTRNG1: es_trng Generic Map (64, 23, 25, 1) Port Map (clk, trng_rst(0), trng_en(0), trng_outpt(63 downto 0), trng_fail(0), trng_done(0));
    ESTRNG2: es_trng Generic Map (64, 11, 13, 1) Port Map (clk, trng_rst(1), trng_en(1), trng_outpt(127 downto 64), trng_fail(1), trng_done(1));
    -- Elementary RO TRNGs
    EROTRNG1: ero_trng Generic Map (64, 23, 25, 20000, 1, 65535) Port Map (clk, trng_rst(2), trng_en(2), trng_outpt(191 downto 128), trng_fail(2), trng_done(2));
    EROTRNG2: ero_trng Generic Map (64, 11, 13, 25000, 1, 65535) Port Map (clk, trng_rst(3), trng_en(3), trng_outpt(255 downto 192), trng_fail(3), trng_done(3));
    -- Coherent sampling RO TRNGs
    COSOTRNG1: coso_trng Generic Map (64, 47, 47, 16, 1, 65535) Port Map (clk, trng_rst(4), trng_en(4), trng_outpt(319 downto 256), coso1_cnt, trng_fail(4), trng_done(4));
    COSOTRNG2: coso_trng Generic Map (64, 23, 23, 16, 1, 65535) Port Map (clk, trng_rst(5), trng_en(5), trng_outpt(383 downto 320), coso2_cnt, trng_fail(5), trng_done(5));
    -- Transition effect RO TRNG
    TEROTRNG: tero_trng Generic Map (64, 5, 50, 8, 1) Port Map (clk, trng_rst(6), trng_en(6), trng_outpt(447 downto 384), tero_cnt, trng_fail(6), trng_done(6));

    core_done(1)                        <= (trng_done(0) OR NOT trng_mask(0)) AND (trng_done(1) OR NOT trng_mask(1)) AND (trng_done(2) OR NOT trng_mask(2)) AND (trng_done(3) OR NOT trng_mask(3)) AND
                                           (trng_done(4) OR NOT trng_mask(4)) AND (trng_done(5) OR NOT trng_mask(5)) AND (trng_done(6) OR NOT trng_mask(6));
    core_fail(1)                        <= (trng_fail(0) AND trng_mask(0)) OR (trng_fail(1) AND trng_mask(1)) OR (trng_fail(2) AND trng_mask(2)) OR (trng_fail(3) AND trng_mask(3)) OR
                                           (trng_fail(4) AND trng_mask(4)) OR (trng_fail(5) AND trng_mask(5)) OR (trng_fail(6) AND trng_mask(6));
    core_ovf(1)                         <= '0';
    results(1)                          <= (31*max_words-1 downto 495 => '0') & trng_fail & tero_cnt & coso2_cnt & coso1_cnt & trng_outpt;

    ------------------------------------------------------------------------------------------------
    -- On-chip jitter measurement (cores 2 to 5), divider k = param
    ------------------------------------------------------------------------------------------------
    JIT0: jitter_meas Generic Map (23, 25, 24, 12, 8, 1048575) Port Map (clk, jit_rst(2), jit_en(2), param, jit_first_cnt(2), jit_sum_d(2), jit_sum_d2(2), core_ovf(2), core_fail(2), core_done(2));
    JIT1: jitter_meas Generic Map (11, 13, 24, 12, 8, 1048575) Port Map (clk, jit_rst(3), jit_en(3), param, jit_first_cnt(3), jit_sum_d(3), jit_sum_d2(3), core_ovf(3), core_fail(3), core_done(3));
    JIT2: jitter_meas Generic Map (47, 47, 24, 12, 8, 1048575) Port Map (clk, jit_rst(4), jit_en(4), param, jit_first_cnt(4), jit_sum_d(4), jit_sum_d2(4), core_ovf(4), core_fail(4), core_done(4));
    JIT3: jitter_meas Generic Map (23, 23, 24, 12, 8, 1048575) Port Map (clk, jit_rst(5), jit_en(5), param, jit_first_cnt(5), jit_sum_d(5), jit_sum_d2(5), core_ovf(5), core_fail(5), core_done(5));
    JIT_RES: for i in 2 to 5 generate
        jit_rst(i)                      <= ctl_core_rst OR NOT sel(i);
        jit_en(i)                       <= ctl_core_en AND sel(i);
        results(i)                      <= (31*max_words-1 downto 74 => '0') & core_fail(i) & core_ovf(i) & jit_sum_d2(i) & jit_sum_d(i) & jit_first_cnt(i);
    end generate;

    -- Unused core numbers 6, 7 and 28 to 31
    UNUSED_LOW: for i in 6 to 7 generate
        core_done(i)                    <= '1';
        core_fail(i)                    <= '0';
        core_ovf(i)                     <= '0';
        results(i)                      <= (others => '0');
    end generate;
    UNUSED_HIGH: for i in 28 to 31 generate
        core_done(i)                    <= '1';
        core_fail(i)                    <= '0';
        core_ovf(i)                     <= '0';
        results(i)                      <= (others => '0');
    end generate;

    ------------------------------------------------------------------------------------------------
    -- iii) LRSS toy ciphers (cores 8 to 27), each with its own PRNG
    ------------------------------------------------------------------------------------------------
    CIPH_CTRL: for i in 8 to 27 generate
        ciph_rst(i)                     <= ctl_core_rst OR NOT sel(i);
        ciph_prng_rst(i)                <= ctl_prng_rst OR NOT sel(i);
        ciph_prng_en(i)                 <= ctl_prng_en AND sel(i);
        core_fail(i)                    <= '0';
        core_ovf(i)                     <= '0';
        results(i)                      <= (31*max_words-1 downto 112 => '0') & ct(i);
    end generate;

    -- mid-pSquare 2.0, 7-bit prime field (p = 127), PriviumLight PRNG
    MPS_B7_D1: lrss_core Generic Map (0, 0, 7, 1) Port Map (clk, ciph_rst(8), ctl_read_inpt, ciph_prng_rst(8), ciph_prng_en(8), plaintext(27 downto 0), key(27 downto 0), seed, ct(8)(27 downto 0), core_done(8));
    MPS_B7_D2_AM: lrss_core Generic Map (0, 0, 7, 2) Port Map (clk, ciph_rst(9), ctl_read_inpt, ciph_prng_rst(9), ciph_prng_en(9), plaintext(55 downto 0), key(55 downto 0), seed, ct(9)(55 downto 0), core_done(9));
    MPS_B7_D2_IPM: lrss_core Generic Map (0, 1, 7, 2) Port Map (clk, ciph_rst(10), ctl_read_inpt, ciph_prng_rst(10), ciph_prng_en(10), plaintext(55 downto 0), key(55 downto 0), seed, ct(10)(55 downto 0), core_done(10));
    MPS_B7_D3_AM: lrss_core Generic Map (0, 0, 7, 3) Port Map (clk, ciph_rst(11), ctl_read_inpt, ciph_prng_rst(11), ciph_prng_en(11), plaintext(83 downto 0), key(83 downto 0), seed, ct(11)(83 downto 0), core_done(11));
    MPS_B7_D3_IPM: lrss_core Generic Map (0, 1, 7, 3) Port Map (clk, ciph_rst(12), ctl_read_inpt, ciph_prng_rst(12), ciph_prng_en(12), plaintext(83 downto 0), key(83 downto 0), seed, ct(12)(83 downto 0), core_done(12));
    MPS_B7_D4_AM: lrss_core Generic Map (0, 0, 7, 4) Port Map (clk, ciph_rst(13), ctl_read_inpt, ciph_prng_rst(13), ciph_prng_en(13), plaintext(111 downto 0), key(111 downto 0), seed, ct(13)(111 downto 0), core_done(13));
    MPS_B7_D4_IPM: lrss_core Generic Map (0, 1, 7, 4) Port Map (clk, ciph_rst(14), ctl_read_inpt, ciph_prng_rst(14), ciph_prng_en(14), plaintext(111 downto 0), key(111 downto 0), seed, ct(14)(111 downto 0), core_done(14));
    -- mid-pSquare 2.0, 13-bit prime field (p = 8191), PriviumLight PRNG
    MPS_B13_D1: lrss_core Generic Map (0, 0, 13, 1) Port Map (clk, ciph_rst(15), ctl_read_inpt, ciph_prng_rst(15), ciph_prng_en(15), plaintext(51 downto 0), key(51 downto 0), seed, ct(15)(51 downto 0), core_done(15));
    MPS_B13_D2_AM: lrss_core Generic Map (0, 0, 13, 2) Port Map (clk, ciph_rst(16), ctl_read_inpt, ciph_prng_rst(16), ciph_prng_en(16), plaintext(103 downto 0), key(103 downto 0), seed, ct(16)(103 downto 0), core_done(16));
    MPS_B13_D2_IPM: lrss_core Generic Map (0, 1, 13, 2) Port Map (clk, ciph_rst(17), ctl_read_inpt, ciph_prng_rst(17), ciph_prng_en(17), plaintext(103 downto 0), key(103 downto 0), seed, ct(17)(103 downto 0), core_done(17));
    -- mid-2Cube, 7-bit binary field (x^7+x+1), Bivium PRNG
    M2C_B7_D1: lrss_core Generic Map (1, 0, 7, 1) Port Map (clk, ciph_rst(18), ctl_read_inpt, ciph_prng_rst(18), ciph_prng_en(18), plaintext(27 downto 0), key(27 downto 0), seed, ct(18)(27 downto 0), core_done(18));
    M2C_B7_D2_AM: lrss_core Generic Map (1, 0, 7, 2) Port Map (clk, ciph_rst(19), ctl_read_inpt, ciph_prng_rst(19), ciph_prng_en(19), plaintext(55 downto 0), key(55 downto 0), seed, ct(19)(55 downto 0), core_done(19));
    M2C_B7_D2_IPM: lrss_core Generic Map (1, 1, 7, 2) Port Map (clk, ciph_rst(20), ctl_read_inpt, ciph_prng_rst(20), ciph_prng_en(20), plaintext(55 downto 0), key(55 downto 0), seed, ct(20)(55 downto 0), core_done(20));
    M2C_B7_D3_AM: lrss_core Generic Map (1, 0, 7, 3) Port Map (clk, ciph_rst(21), ctl_read_inpt, ciph_prng_rst(21), ciph_prng_en(21), plaintext(83 downto 0), key(83 downto 0), seed, ct(21)(83 downto 0), core_done(21));
    M2C_B7_D3_IPM: lrss_core Generic Map (1, 1, 7, 3) Port Map (clk, ciph_rst(22), ctl_read_inpt, ciph_prng_rst(22), ciph_prng_en(22), plaintext(83 downto 0), key(83 downto 0), seed, ct(22)(83 downto 0), core_done(22));
    M2C_B7_D4_AM: lrss_core Generic Map (1, 0, 7, 4) Port Map (clk, ciph_rst(23), ctl_read_inpt, ciph_prng_rst(23), ciph_prng_en(23), plaintext(111 downto 0), key(111 downto 0), seed, ct(23)(111 downto 0), core_done(23));
    M2C_B7_D4_IPM: lrss_core Generic Map (1, 1, 7, 4) Port Map (clk, ciph_rst(24), ctl_read_inpt, ciph_prng_rst(24), ciph_prng_en(24), plaintext(111 downto 0), key(111 downto 0), seed, ct(24)(111 downto 0), core_done(24));
    -- mid-2Cube, 13-bit binary field (x^13+x^4+x^3+x+1), Bivium PRNG
    M2C_B13_D1: lrss_core Generic Map (1, 0, 13, 1) Port Map (clk, ciph_rst(25), ctl_read_inpt, ciph_prng_rst(25), ciph_prng_en(25), plaintext(51 downto 0), key(51 downto 0), seed, ct(25)(51 downto 0), core_done(25));
    M2C_B13_D2_AM: lrss_core Generic Map (1, 0, 13, 2) Port Map (clk, ciph_rst(26), ctl_read_inpt, ciph_prng_rst(26), ciph_prng_en(26), plaintext(103 downto 0), key(103 downto 0), seed, ct(26)(103 downto 0), core_done(26));
    M2C_B13_D2_IPM: lrss_core Generic Map (1, 1, 13, 2) Port Map (clk, ciph_rst(27), ctl_read_inpt, ciph_prng_rst(27), ciph_prng_en(27), plaintext(103 downto 0), key(103 downto 0), seed, ct(27)(103 downto 0), core_done(27));

    -- Unused ciphertext bits
    ct(8)(111 downto 28) <= (others => '0');
    ct(9)(111 downto 56) <= (others => '0');
    ct(10)(111 downto 56) <= (others => '0');
    ct(11)(111 downto 84) <= (others => '0');
    ct(12)(111 downto 84) <= (others => '0');
    ct(15)(111 downto 52) <= (others => '0');
    ct(16)(111 downto 104) <= (others => '0');
    ct(17)(111 downto 104) <= (others => '0');
    ct(18)(111 downto 28) <= (others => '0');
    ct(19)(111 downto 56) <= (others => '0');
    ct(20)(111 downto 56) <= (others => '0');
    ct(21)(111 downto 84) <= (others => '0');
    ct(22)(111 downto 84) <= (others => '0');
    ct(25)(111 downto 52) <= (others => '0');
    ct(26)(111 downto 104) <= (others => '0');
    ct(27)(111 downto 104) <= (others => '0');

end Behavioral;
