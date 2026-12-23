// Assay v0.2 Self-Hosted Compiler — Stage 13: Diagnostics, Memory Table & Verdict Box
// Records up to 16 errors (err_buf) + 16 warnings (warn_buf) in .bss arenas.
// Stage codes: 0=SYS, 1=CODE, 2=TYPE, 3=MEM, 4=VERDICT
// Status codes in g_state[19..23]: 0=SKIP, 1=PASS, 2=FAIL

function diag_reset(): void {
    g_state[12] = 0;
    g_state[13] = 0;
    g_state[14] = 0;
    g_state[15] = 0;
    return;
}

function diag_add_error(code: i64, stage: i64, line: i64, col: i64, len: i64): void {
    var cnt: i64 = g_state[12];
    if (cnt >= 16) {
        g_state[13] = g_state[13] + 1;
        return;
    }
    var base: i64 = cnt * 8;
    err_buf[base + 0] = code;
    err_buf[base + 1] = stage;
    err_buf[base + 2] = line;
    err_buf[base + 3] = col;
    err_buf[base + 4] = len;
    err_buf[base + 5] = 0;
    g_state[12] = cnt + 1;
    return;
}

function diag_add_warn(code: i64, stage: i64, line: i64, col: i64, len: i64): void {
    var cnt: i64 = g_state[14];
    if (cnt >= 16) {
        g_state[15] = g_state[15] + 1;
        return;
    }
    var base: i64 = cnt * 8;
    warn_buf[base + 0] = code;
    warn_buf[base + 1] = stage;
    warn_buf[base + 2] = line;
    warn_buf[base + 3] = col;
    warn_buf[base + 4] = len;
    warn_buf[base + 5] = 1;
    g_state[14] = cnt + 1;
    return;
}

function diag_has_errors(): bool {
    return (g_state[12] > 0) || (g_state[13] > 0);
}

function diag_exit_code(): i64 {
    if (g_state[12] == 0) {
        return 0;
    }
    var code: i64 = err_buf[0];
    if (code >= 400) { return 5; }
    if (code >= 300) { return 4; }
    if (code >= 200) { return 3; }
    if (code >= 100) { return 2; }
    return 1;
}

function diag_esc_seq(kind: i64): void {
    if (g_state[34] == 0) {
        return;
    }
    write_byte(27);
    write_byte(91);
    if (kind == 0) {
        write_byte(48);
        write_byte(109);
        return;
    }
    if (kind == 2) {
        write_byte(50);
        write_byte(109);
        return;
    }
    write_byte(49);
    write_byte(59);
    write_byte(51);
    if (kind == 1) { write_byte(49); }
    if (kind == 3) { write_byte(50); }
    if (kind == 4) { write_byte(51); }
    if (kind == 5) { write_byte(54); }
    write_byte(109);
    return;
}

function diag_put_stage_name(stage: i64): void {
    if (stage == 0) {
        write_byte(83); write_byte(89); write_byte(83);
        write_byte(84); write_byte(69); write_byte(77);
        return;
    }
    if (stage == 1) {
        write_byte(67); write_byte(79); write_byte(68); write_byte(69);
        return;
    }
    if (stage == 2) {
        write_byte(84); write_byte(89); write_byte(80); write_byte(69);
        return;
    }
    if (stage == 3) {
        write_byte(77); write_byte(69); write_byte(77);
        write_byte(79); write_byte(82); write_byte(89);
        return;
    }
    write_byte(86); write_byte(69); write_byte(82);
    write_byte(68); write_byte(73); write_byte(67); write_byte(84);
    return;
}

function diag_print_card(code: i64, stage: i64, line: i64, col: i64, len: i64, is_warn: i64): void {
    diag_esc_seq(2);
    write_byte(43); write_byte(45);
    diag_esc_seq(5);
    write_byte(91);
    diag_put_stage_name(stage);
    write_byte(93);
    write_byte(32);
    if (is_warn == 0) {
        diag_esc_seq(1);
        write_byte(69);
    } else {
        diag_esc_seq(4);
        write_byte(87);
    }
    io_put_u64(code);
    diag_esc_seq(0);
    if (line > 0) {
        write_byte(32);
        io_put_u64(line);
        write_byte(58);
        io_put_u64(col);
        if (len > 0) {
            write_byte(32);
            write_byte(40);
            io_put_u64(len);
            write_byte(41);
        }
    }
    io_put_nl();
    return;
}

function diag_print_all(): void {
    var i: i64 = 0;
    var ec: i64 = g_state[12];
    while (i < ec) {
        var b: i64 = i * 8;
        diag_print_card(err_buf[b + 0], err_buf[b + 1], err_buf[b + 2], err_buf[b + 3], err_buf[b + 4], 0);
        i = i + 1;
    }
    if (g_state[13] > 0) {
        write_byte(46); write_byte(46); write_byte(46); write_byte(32);
        io_put_u64(g_state[13]);
        io_put_nl();
    }
    var wc: i64 = g_state[14];
    i = 0;
    while (i < wc) {
        var wb: i64 = i * 8;
        diag_print_card(warn_buf[wb + 0], warn_buf[wb + 1], warn_buf[wb + 2], warn_buf[wb + 3], warn_buf[wb + 4], 1);
        i = i + 1;
    }
    return;
}

function diag_u64_len(val: i64): i64 {
    if (val < 10) { return 1; }
    var n: i64 = val;
    var len: i64 = 0;
    while (n > 0) {
        n = n / 10;
        len = len + 1;
    }
    return len;
}

function diag_put_repeat(b: u8, cnt: i64): void {
    var i: i64 = 0;
    while (i < cnt) {
        write_byte(b);
        i = i + 1;
    }
    return;
}

function diag_put_u64_pad(val: i64, width: i64): void {
    var dlen: i64 = diag_u64_len(val);
    if (dlen < width) {
        diag_put_repeat(32, width - dlen);
    }
    io_put_u64(val);
    return;
}

function diag_put_utf8_3(b0: u8, b1: u8, b2: u8): void {
    write_byte(b0);
    write_byte(b1);
    write_byte(b2);
    return;
}

function diag_put_utf8_h_rep(cnt: i64): void {
    var i: i64 = 0;
    while (i < cnt) {
        diag_put_utf8_3(226, 148, 128);
        i = i + 1;
    }
    return;
}

function diag_put_utf8_dh_rep(cnt: i64): void {
    var i: i64 = 0;
    while (i < cnt) {
        diag_put_utf8_3(226, 149, 144);
        i = i + 1;
    }
    return;
}

function diag_put_gutter(): void {
    diag_esc_seq(2);
    write_byte(32);
    diag_put_utf8_3(226, 148, 130);
    write_byte(32);
    diag_esc_seq(0);
    return;
}

function diag_put_vb_left(): void {
    diag_esc_seq(2);
    diag_put_utf8_3(226, 149, 145);
    write_byte(32);
    write_byte(32);
    diag_esc_seq(0);
    return;
}

function diag_put_vb_right(): void {
    diag_esc_seq(2);
    write_byte(32);
    diag_put_utf8_3(226, 149, 145);
    diag_esc_seq(0);
    io_put_nl();
    return;
}

function diag_put_vb_label(s: i64): void {
    diag_esc_seq(5);
    io_put_u64(s + 1);
    write_byte(46);
    write_byte(32);
    if (s == 0) {
        // "CODE CHECKER   " (15 chars)
        write_byte(67); write_byte(79); write_byte(68); write_byte(69);
        write_byte(32);
        write_byte(67); write_byte(72); write_byte(69); write_byte(67);
        write_byte(75); write_byte(69); write_byte(82);
        diag_put_repeat(32, 3);
    }
    if (s == 1) {
        // "TYPE CHECKER   " (15 chars)
        write_byte(84); write_byte(89); write_byte(80); write_byte(69);
        write_byte(32);
        write_byte(67); write_byte(72); write_byte(69); write_byte(67);
        write_byte(75); write_byte(69); write_byte(82);
        diag_put_repeat(32, 3);
    }
    if (s == 2) {
        // "IR LOWERING    " (15 chars)
        write_byte(73); write_byte(82); write_byte(32);
        write_byte(76); write_byte(79); write_byte(87); write_byte(69);
        write_byte(82); write_byte(73); write_byte(78); write_byte(71);
        diag_put_repeat(32, 4);
    }
    if (s == 3) {
        // "MEMORY CHECKER " (15 chars)
        write_byte(77); write_byte(69); write_byte(77); write_byte(79);
        write_byte(82); write_byte(89); write_byte(32);
        write_byte(67); write_byte(72); write_byte(69); write_byte(67);
        write_byte(75); write_byte(69); write_byte(82);
        write_byte(32);
    }
    if (s == 4) {
        // "FINAL VERDICT  " (15 chars)
        write_byte(70); write_byte(73); write_byte(78); write_byte(65);
        write_byte(76); write_byte(32);
        write_byte(86); write_byte(69); write_byte(82); write_byte(68);
        write_byte(73); write_byte(67); write_byte(84);
        diag_put_repeat(32, 2);
    }
    diag_esc_seq(0);
    return;
}

function diag_put_dash_pad(): void {
    diag_esc_seq(2);
    diag_put_utf8_3(226, 128, 148);
    diag_put_repeat(32, 28);
    diag_esc_seq(0);
    return;
}

function diag_print_status(st: i64): void {
    if (st == 1) {
        diag_esc_seq(3);
        write_byte(80); write_byte(65); write_byte(83); write_byte(83);
        diag_esc_seq(0);
        return;
    }
    if (st == 2) {
        diag_esc_seq(1);
        write_byte(70); write_byte(65); write_byte(73); write_byte(76);
        diag_esc_seq(0);
        return;
    }
    diag_esc_seq(4);
    write_byte(83); write_byte(75); write_byte(73); write_byte(80);
    diag_esc_seq(0);
    return;
}

function diag_print_mem_table(): void {
    var fcnt: i64 = g_state[9];
    if (fcnt == 0) {
        return;
    }

    // Compute dynamic Function column width: max(12, max(name_len))
    var col_w: i64 = 12;
    var i: i64 = 0;
    while (i < fcnt) {
        var fsid: i64 = func_buf[i * 8 + 0];
        var nlen: i64 = cc_hi(sym_buf[fsid * 8 + 6]);
        if (nlen > col_w) {
            col_w = nlen;
        }
        i = i + 1;
    }

    // Header: "\n  Function" + pad + " │ Alloc   │ Used    │ Pad     │ Stack\n"
    io_put_nl();
    write_byte(32); write_byte(32);
    write_byte(70); write_byte(117); write_byte(110); write_byte(99);
    write_byte(116); write_byte(105); write_byte(111); write_byte(110);
    diag_put_repeat(32, col_w - 8);
    write_byte(32); diag_put_utf8_3(226, 148, 130); write_byte(32);
    write_byte(65); write_byte(108); write_byte(108); write_byte(111); write_byte(99);
    diag_put_repeat(32, 3);
    diag_put_utf8_3(226, 148, 130); write_byte(32);
    write_byte(85); write_byte(115); write_byte(101); write_byte(100);
    diag_put_repeat(32, 4);
    diag_put_utf8_3(226, 148, 130); write_byte(32);
    write_byte(80); write_byte(97); write_byte(100);
    diag_put_repeat(32, 5);
    diag_put_utf8_3(226, 148, 130); write_byte(32);
    write_byte(83); write_byte(116); write_byte(97); write_byte(99); write_byte(107);
    io_put_nl();

    // Separator: dim "  " + (col_w+1)*"─" + "┼─────────┼─────────┼─────────┼──────────────────────\n"
    diag_esc_seq(2);
    write_byte(32); write_byte(32);
    diag_put_utf8_h_rep(col_w + 1);
    diag_put_utf8_3(226, 148, 188); diag_put_utf8_h_rep(9);
    diag_put_utf8_3(226, 148, 188); diag_put_utf8_h_rep(9);
    diag_put_utf8_3(226, 148, 188); diag_put_utf8_h_rep(9);
    diag_put_utf8_3(226, 148, 188); diag_put_utf8_h_rep(22);
    diag_esc_seq(0);
    io_put_nl();

    i = 0;
    while (i < fcnt) {
        var b: i64 = i * 8;
        var fsid2: i64 = func_buf[i * 8 + 0];
        var packed_name: i64 = sym_buf[fsid2 * 8 + 6];
        var noff: i64 = cc_lo(packed_name);
        var nlen2: i64 = cc_hi(packed_name);

        write_byte(32); write_byte(32);
        io_put_src_slice(noff, nlen2);
        if (nlen2 < col_w) {
            diag_put_repeat(32, col_w - nlen2);
        }

        diag_put_gutter();
        diag_put_u64_pad(mem_report_buf[b + 0], 5);
        write_byte(32); write_byte(66);

        diag_put_gutter();
        diag_put_u64_pad(mem_report_buf[b + 1], 5);
        write_byte(32); write_byte(66);

        diag_put_gutter();
        diag_put_u64_pad(mem_report_buf[b + 2], 5);
        write_byte(32); write_byte(66);

        diag_put_gutter();
        if (mem_report_buf[b + 3] == 0) {
            diag_esc_seq(3);
            write_byte(66); write_byte(79); write_byte(85);
            write_byte(78); write_byte(68); write_byte(69); write_byte(68);
            diag_esc_seq(0);
        } else {
            diag_esc_seq(4);
            write_byte(85); write_byte(78); write_byte(66);
            write_byte(79); write_byte(85); write_byte(78);
            write_byte(68); write_byte(69); write_byte(68);
            write_byte(32); write_byte(40);
            write_byte(114); write_byte(101); write_byte(99);
            write_byte(117); write_byte(114); write_byte(115);
            write_byte(105); write_byte(111); write_byte(110);
            write_byte(41);
            diag_esc_seq(0);
        }
        io_put_nl();
        i = i + 1;
    }
    io_put_nl();
    return;
}

function diag_print_verdict(): void {
    // Top border: "╔" + 19*"═" + " ASSAY FINAL VERDICT " + 20*"═" + "╗\n" (62 cols)
    diag_esc_seq(2);
    diag_put_utf8_3(226, 149, 148);
    diag_put_utf8_dh_rep(19);
    write_byte(32);
    write_byte(65); write_byte(83); write_byte(83); write_byte(65); write_byte(89);
    write_byte(32);
    write_byte(70); write_byte(73); write_byte(78); write_byte(65); write_byte(76);
    write_byte(32);
    write_byte(86); write_byte(69); write_byte(82); write_byte(68);
    write_byte(73); write_byte(67); write_byte(84);
    write_byte(32);
    diag_put_utf8_dh_rep(20);
    diag_put_utf8_3(226, 149, 151);
    diag_esc_seq(0);
    io_put_nl();

    var s: i64 = 0;
    while (s < 5) {
        var st: i64 = g_state[19 + s];
        diag_put_vb_left();
        diag_put_vb_label(s);
        diag_put_gutter();
        diag_print_status(st);
        diag_put_gutter();

        if (s == 0 || s == 1 || s == 3) {
            if (st == 1) {
                diag_esc_seq(5);
                write_byte(73); write_byte(68);
                if (s == 0) { write_byte(49); }
                if (s == 1) { write_byte(50); }
                if (s == 3) { write_byte(51); }
                write_byte(58); write_byte(32);
                if (s == 0) { io_put_hex64(g_state[16]); }
                if (s == 1) { io_put_hex64(g_state[17]); }
                if (s == 3) { io_put_hex64(g_state[18]); }
                diag_esc_seq(0);
                diag_put_repeat(32, 6);
            } else {
                diag_put_dash_pad();
            }
        }
        if (s == 2) {
            if (st == 1) {
                var ops: i64 = g_state[11];
                var olen: i64 = diag_u64_len(ops);
                var pad_w: i64 = 5;
                if (olen > pad_w) { pad_w = olen; }
                diag_put_u64_pad(ops, pad_w);
                write_byte(32); write_byte(111); write_byte(112); write_byte(115);
                if (29 > pad_w + 4) {
                    diag_put_repeat(32, 29 - (pad_w + 4));
                }
            } else {
                diag_put_dash_pad();
            }
        }
        if (s == 4) {
            if (st == 1) {
                // "chain + IR audit verified    " (29 chars)
                write_byte(99); write_byte(104); write_byte(97); write_byte(105); write_byte(110);
                write_byte(32); write_byte(43); write_byte(32);
                write_byte(73); write_byte(82); write_byte(32);
                write_byte(97); write_byte(117); write_byte(100); write_byte(105); write_byte(116);
                write_byte(32);
                write_byte(118); write_byte(101); write_byte(114); write_byte(105);
                write_byte(102); write_byte(105); write_byte(101); write_byte(100);
                diag_put_repeat(32, 4);
            } else {
                if (st == 2) {
                    // "blocked before codegen       " (29 chars)
                    write_byte(98); write_byte(108); write_byte(111); write_byte(99);
                    write_byte(107); write_byte(101); write_byte(100); write_byte(32);
                    write_byte(98); write_byte(101); write_byte(102); write_byte(111);
                    write_byte(114); write_byte(101); write_byte(32);
                    write_byte(99); write_byte(111); write_byte(100); write_byte(101);
                    write_byte(103); write_byte(101); write_byte(110);
                    diag_put_repeat(32, 7);
                } else {
                    diag_put_dash_pad();
                }
            }
        }
        diag_put_vb_right();
        s = s + 1;
    }

    // Mid border: "╠" + 60*"═" + "╣\n"
    diag_esc_seq(2);
    diag_put_utf8_3(226, 149, 160);
    diag_put_utf8_dh_rep(60);
    diag_put_utf8_3(226, 149, 163);
    diag_esc_seq(0);
    io_put_nl();

    // Result line: 62 cols total
    diag_put_vb_left();
    if (g_state[24] == 1) {
        diag_esc_seq(3);
        write_byte(82); write_byte(69); write_byte(83); write_byte(85);
        write_byte(76); write_byte(84); write_byte(58); write_byte(32);
        write_byte(65); write_byte(80); write_byte(80); write_byte(82);
        write_byte(79); write_byte(86); write_byte(69); write_byte(68);
        diag_put_repeat(32, 2);
        diag_esc_seq(0);
    } else {
        diag_esc_seq(1);
        write_byte(82); write_byte(69); write_byte(83); write_byte(85);
        write_byte(76); write_byte(84); write_byte(58); write_byte(32);
        write_byte(82); write_byte(69); write_byte(74); write_byte(69);
        write_byte(67); write_byte(84); write_byte(69); write_byte(68);
        diag_put_repeat(32, 2);
        diag_esc_seq(0);
    }
    diag_put_gutter();
    diag_put_u64_pad(g_state[12] + g_state[13], 2);
    write_byte(32); write_byte(101); write_byte(114); write_byte(114);
    write_byte(44); write_byte(32);
    diag_put_u64_pad(g_state[14] + g_state[15], 2);
    write_byte(32); write_byte(119); write_byte(97); write_byte(114); write_byte(110);
    write_byte(32);
    diag_put_gutter();
    if (g_state[24] == 1) {
        // "emitted .s        " (18 chars)
        write_byte(101); write_byte(109); write_byte(105); write_byte(116);
        write_byte(116); write_byte(101); write_byte(100); write_byte(32);
        write_byte(46); write_byte(115);
        diag_put_repeat(32, 8);
    } else {
        // "no output         " (18 chars)
        write_byte(110); write_byte(111); write_byte(32);
        write_byte(111); write_byte(117); write_byte(116);
        write_byte(112); write_byte(117); write_byte(116);
        diag_put_repeat(32, 9);
    }
    diag_esc_seq(2);
    diag_put_utf8_3(226, 149, 145);
    diag_esc_seq(0);
    io_put_nl();

    // Bottom border: "╚" + 60*"═" + "╝\n"
    diag_esc_seq(2);
    diag_put_utf8_3(226, 149, 154);
    diag_put_utf8_dh_rep(60);
    diag_put_utf8_3(226, 149, 157);
    diag_esc_seq(0);
    io_put_nl();
    return;
}
