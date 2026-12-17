integer errors, core, i, words, trig_cycles, t0;
reg [30:0] w;
reg [495:0] result;
reg [111:0] pt, key;
reg [319:0] seed;
reg [51:0] clear, exp_ct;
integer c, ipm, n, d;

// Clock Process
always begin
    clk <= 0;
    #(clk_period/2);
    clk <= 1;
    #(clk_period/2);
end

always @(posedge clk) begin
    if (trigger === 1'b1) trig_cycles = trig_cycles + 1;
end

// cipher cores 8..27: (cipher, ipm, bits, d)
function integer core_cipher(input integer k); core_cipher = (k >= 18) ? 1 : 0; endfunction
function integer core_idx(input integer k); core_idx = (k >= 18) ? k - 18 : k - 8; endfunction
function integer core_ipm(input integer k);
    integer j;
    begin
        j = core_idx(k);
        core_ipm = (j == 2 || j == 4 || j == 6 || j == 9) ? 1 : 0;
    end
endfunction
function integer core_bits(input integer k); core_bits = (core_idx(k) >= 7) ? 13 : 7; endfunction
function integer core_d(input integer k);
    integer j;
    begin
        j = core_idx(k);
        case (j)
            0, 7: core_d = 1;
            3, 4: core_d = 3;
            5, 6: core_d = 4;
            default: core_d = 2;
        endcase
    end
endfunction

// reference vectors (word 0 first)
function integer pt_word(input integer nb, input integer idx);
    begin
        if (nb == 13) pt_word = (idx == 0) ? 8190 : (idx == 1) ? 4096 : (idx == 2) ? 2730 : 17;
        else          pt_word = (idx == 0) ? 126 : (idx == 1) ? 64 : (idx == 2) ? 42 : 17;
    end
endfunction
function integer key_word(input integer nb, input integer idx);
    begin
        if (nb == 13) key_word = (idx == 0) ? 6143 : (idx == 1) ? 11 : (idx == 2) ? 1638 : 8189;
        else          key_word = (idx == 0) ? 95 : (idx == 1) ? 11 : (idx == 2) ? 25 : 125;
    end
endfunction
function integer weight(input integer ip, input integer nb, input integer s);
    begin
        if (ip == 0) weight = 1;
        else if (nb == 13) weight = (s == 0) ? 518 : (s == 1) ? 2979 : (s == 2) ? 3336 : 6106;
        else weight = (s == 0) ? 123 : (s == 1) ? 97 : (s == 2) ? 68 : 15;
    end
endfunction
function [51:0] expected(input integer ci, input integer nb);
    begin
        if (ci == 0) expected = (nb == 13) ? 52'h7C650D2687000 : 52'h000000FC1CB8E;
        else         expected = (nb == 13) ? 52'hF83C73AE7C4D2 : 52'h000000BB7D215;
    end
endfunction

// field arithmetic: ci = 0 GF(2^nb-1), ci = 1 GF(2^nb)
function integer fmul(input integer ci, input integer nb, input integer a, input integer b);
    reg [15:0] term, res, poly;
    integer k;
    begin
        if (ci == 0) fmul = (a * b) % ((1 << nb) - 1);
        else begin
            poly = (nb == 13) ? 16'h201B : 16'h0083;
            term = a[15:0];
            res = 16'h0;
            for (k = 0; k < nb; k = k + 1) begin
                if (b[k]) res = res ^ term;
                term = term << 1;
                if (term[nb]) term = term ^ poly;
            end
            fmul = res;
        end
    end
endfunction
function integer fadd(input integer ci, input integer nb, input integer a, input integer b);
    fadd = (ci == 0) ? (a + b) % ((1 << nb) - 1) : (a ^ b);
endfunction
function integer fsub(input integer ci, input integer nb, input integer a, input integer b);
    fsub = (ci == 0) ? (a + ((1 << nb) - 1) - (b % ((1 << nb) - 1))) % ((1 << nb) - 1) : (a ^ b);
endfunction
function integer finv(input integer ci, input integer nb, input integer a);
    integer x;
    begin
        finv = 0;
        for (x = (1 << nb) - 1; x >= 1; x = x - 1)
            if (fmul(ci, nb, x, a) == 1) finv = x;
    end
endfunction

// d shares per word, word 0 in the most significant position
function [111:0] encode(input integer ci, input integer ip, input integer nb, input integer dd, input integer is_key, input integer sd);
    integer ww, s, sample, total, first, lo, k;
    reg [111:0] v;
    reg [15:0] sh [0:3];
    begin
        v = 112'h0;
        for (ww = 0; ww < 4; ww = ww + 1) begin
            sample = sd + 7*ww;
            total = 0;
            for (s = 1; s < dd; s = s + 1) begin
                sample = (17*sample + 3) % ((1 << nb) - 1);
                sh[s] = sample;
                total = fadd(ci, nb, total, fmul(ci, nb, sample, weight(ip, nb, s)));
            end
            first = fmul(ci, nb, fsub(ci, nb, (is_key != 0) ? key_word(nb, ww) : pt_word(nb, ww), total), finv(ci, nb, weight(ip, nb, 0)));
            sh[0] = first;
            lo = (3-ww)*dd*nb;
            for (s = 0; s < dd; s = s + 1)
                for (k = 0; k < nb; k = k + 1)
                    v[lo + s*nb + k] = sh[s][k];
        end
        encode = v;
    end
endfunction

function [51:0] decode(input integer ci, input integer ip, input integer nb, input integer dd, input [111:0] v);
    integer ww, s, total, lo, k, part;
    reg [51:0] r;
    begin
        r = 52'h0;
        for (ww = 0; ww < 4; ww = ww + 1) begin
            total = 0;
            lo = (3-ww)*dd*nb;
            for (s = 0; s < dd; s = s + 1) begin
                part = 0;
                for (k = 0; k < nb; k = k + 1)
                    part = part | (v[lo + s*nb + k] << k);
                total = fadd(ci, nb, total, fmul(ci, nb, part, weight(ip, nb, s)));
            end
            for (k = 0; k < nb; k = k + 1)
                r[(3-ww)*nb + k] = total[k];
        end
        decode = r;
    end
endfunction

task put(input [2:0] a, input [15:0] v);
    begin
        @(negedge clk);
        address = a;
        data_in = v;
        write = 1'b1;
        @(negedge clk);
        write = 1'b0;
    end
endtask

task get(input [2:0] a, output [30:0] v);
    begin
        @(negedge clk);
        address = a;
        read = 1'b1;
        #(clk_period/2 - 2);
        v = data_out;
        @(negedge clk);
        read = 1'b0;
    end
endtask

task run(input integer k, input [15:0] param, input integer max_polls);
    integer p;
    begin
        put(3'b000, {8'h00, 3'b101, k[4:0]});
        put(3'b001, param);
        put(3'b000, {8'h00, 3'b011, k[4:0]});
        p = 0;
        w = 31'h0;
        while (w[30] !== 1'b1 && p < max_polls) begin
            get(3'b100, w);
            p = p + 1;
        end
        if (w[30] !== 1'b1) begin
            $display("core %0d: timeout", k);
            errors = errors + 1;
        end
        get(3'b111, w);
        words = w[14:10];
        result = 496'h0;
        for (i = words - 1; i >= 0; i = i - 1) begin
            get(3'b101, w);
            result[31*i +: 31] = w;
        end
    end
endtask

initial begin
    errors = 0;
    trig_cycles = 0;
    rst = 1'b1;
    read = 1'b0;
    write = 1'b0;
    address = 3'b000;
    data_in = 16'h0000;
    #(5*clk_period);
    @(negedge clk);
    rst = 1'b0;

    put(3'b000, 16'h0000);
    get(3'b111, w);
    if (w[30:16] != 15'h4C52 || w[14:10] != 12 || w[9:0] != 352) begin
        $display("FAILURE info register: %h", w);
        errors = errors + 1;
    end

    for (core = 8; core < 28; core = core + 1) begin
        c = core_cipher(core);
        ipm = core_ipm(core);
        n = core_bits(core);
        d = core_d(core);
        pt = encode(c, ipm, n, d, 0, 17 + core);
        key = encode(c, ipm, n, d, 1, 43 + core);
        for (i = 0; i < 40; i = i + 1)
            seed[8*i +: 8] = (i*101 + core*13) % 256;
        put(3'b000, {8'h00, 3'b101, core[4:0]});
        for (i = 19; i >= 0; i = i - 1)
            put(3'b110, seed[16*i +: 16]);
        for (i = 6; i >= 0; i = i - 1) begin
            put(3'b011, key[16*i +: 16]);
            put(3'b010, pt[16*i +: 16]);
        end
        t0 = trig_cycles;
        run(core, 16'h0000, 400);
        clear = decode(c, ipm, n, d, result[111:0]);
        exp_ct = expected(c, n);
        if (clear == exp_ct) begin
            $display("PASS core %0d (cipher %0d, ipm %0d, %0d bit, d = %0d): ciphertext %h, trigger %0d cycles", core, c, ipm, n, d, clear, trig_cycles - t0);
        end else begin
            $display("FAIL core %0d (cipher %0d, ipm %0d, %0d bit, d = %0d): got %h, expected %h", core, c, ipm, n, d, clear, exp_ct);
            errors = errors + 1;
        end
    end

    if (errors == 0) $display("SUCCESS");
    else $display("FAILURE (%0d errors)", errors);
    $finish;
end
