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
    var i: i64 = 0;
    while (i < fcnt) {
        var b: i64 = i * 8;
        write_byte(32); write_byte(32);
        write_byte(102); write_byte(110); write_byte(35);
        io_put_u64(i);
        write_byte(32); write_byte(124); write_byte(32);
        io_put_u64(mem_report_buf[b + 0]);
        write_byte(66);
        write_byte(32); write_byte(124); write_byte(32);
        io_put_u64(mem_report_buf[b + 1]);
        write_byte(66);
        write_byte(32); write_byte(124); write_byte(32);
        io_put_u64(mem_report_buf[b + 2]);
        write_byte(66);
        write_byte(32); write_byte(124); write_byte(32);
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
            diag_esc_seq(0);
        }
        io_put_nl();
        i = i + 1;
    }
    return;
}

function diag_print_verdict(): void {
    diag_esc_seq(2);
    write_byte(61); write_byte(61); write_byte(32);
    write_byte(65); write_byte(83); write_byte(83); write_byte(65); write_byte(89);
    write_byte(32); write_byte(86); write_byte(69); write_byte(82);
    write_byte(68); write_byte(73); write_byte(67); write_byte(84);
    write_byte(32); write_byte(61); write_byte(61);
    diag_esc_seq(0);
    io_put_nl();

    var s: i64 = 0;
    while (s < 5) {
        write_byte(32);
        io_put_u64(s + 1);
        write_byte(46); write_byte(32);
        diag_put_stage_name(s);
        write_byte(32); write_byte(124); write_byte(32);
        diag_print_status(g_state[19 + s]);
        if (s == 0 && g_state[19] == 1) {
            write_byte(32); write_byte(124); write_byte(32);
            io_put_hex64(g_state[16]);
        }
        if (s == 1 && g_state[20] == 1) {
            write_byte(32); write_byte(124); write_byte(32);
            io_put_hex64(g_state[17]);
        }
        if (s == 3 && g_state[22] == 1) {
            write_byte(32); write_byte(124); write_byte(32);
            io_put_hex64(g_state[18]);
        }
        io_put_nl();
        s = s + 1;
    }

    if (g_state[24] == 1) {
        diag_esc_seq(3);
        write_byte(65); write_byte(80); write_byte(80); write_byte(82);
        write_byte(79); write_byte(86); write_byte(69); write_byte(68);
        diag_esc_seq(0);
    } else {
        diag_esc_seq(1);
        write_byte(82); write_byte(69); write_byte(74); write_byte(69);
        write_byte(67); write_byte(84); write_byte(69); write_byte(68);
        diag_esc_seq(0);
    }
    write_byte(32); write_byte(124); write_byte(32);
    io_put_u64(g_state[12]);
    write_byte(32); write_byte(101); write_byte(114); write_byte(114);
    write_byte(44); write_byte(32);
    io_put_u64(g_state[14]);
    write_byte(32); write_byte(119); write_byte(97); write_byte(114); write_byte(110);
    io_put_nl();
    return;
}
