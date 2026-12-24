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

function diag_put_str(s: str): void {
    var i: i64 = 0;
    var n: i64 = str_len(s);
    while (i < n) {
        write_byte(str_byte(s, i));
        i = i + 1;
    }
    return;
}

function diag_put_u64_zpad3(val: i64): void {
    if (val < 10) {
        write_byte(48);
        write_byte(48);
    } else {
        if (val < 100) {
            write_byte(48);
        }
    }
    io_put_u64(val);
    return;
}

function diag_stage_name_len(stage: i64): i64 {
    if (stage == 0) { return 6; } // SYSTEM
    if (stage == 1) { return 4; } // CODE
    if (stage == 2) { return 4; } // TYPE
    if (stage == 3) { return 6; } // MEMORY
    return 7;                     // VERDICT
}

function diag_i64_to_u8(v: i64): u8 {
    var r: u8 = 0;
    if ((v & 128) != 0) { r = r | 128; }
    if ((v & 64) != 0) { r = r | 64; }
    if ((v & 32) != 0) { r = r | 32; }
    if ((v & 16) != 0) { r = r | 16; }
    if ((v & 8) != 0) { r = r | 8; }
    if ((v & 4) != 0) { r = r | 4; }
    if ((v & 2) != 0) { r = r | 2; }
    if ((v & 1) != 0) { r = r | 1; }
    return r;
}

function diag_basename_start(arg_idx: i64): i64 {
    var n: i64 = arg_len(arg_idx);
    var start: i64 = 0;
    var i: i64 = 0;
    while (i < n) {
        var b: i64 = arg_byte(arg_idx, i);
        if (b == 47 || b == 92) {
            start = i + 1;
        }
        i = i + 1;
    }
    return start;
}

function diag_put_basename(arg_idx: i64, start: i64): void {
    var n: i64 = arg_len(arg_idx);
    var i: i64 = start;
    while (i < n) {
        write_byte(diag_i64_to_u8(arg_byte(arg_idx, i)));
        i = i + 1;
    }
    return;
}

function diag_src_line_start(target: i64): i64 {
    if (target <= 0) { return 0 - 1; }
    var slen: i64 = g_state[0];
    var pos: i64 = 0;
    var cur: i64 = 1;
    while (cur < target) {
        if (pos >= slen) { return 0 - 1; }
        if (src_get_u8(pos) == 10) {
            cur = cur + 1;
        }
        pos = pos + 1;
    }
    if (pos >= slen && target > 1) { return 0 - 1; }
    return pos;
}

function diag_src_line_len(start: i64): i64 {
    var slen: i64 = g_state[0];
    var pos: i64 = start;
    while (pos < slen) {
        var b: u8 = src_get_u8(pos);
        if (b == 10 || b == 13) {
            return pos - start;
        }
        pos = pos + 1;
    }
    return pos - start;
}

function diag_put_src_line(start: i64, lcount: i64): void {
    var i: i64 = 0;
    while (i < lcount) {
        write_byte(src_get_u8(start + i));
        i = i + 1;
    }
    return;
}

function diag_get_msg(code: i64, is_warn: i64): str {
    if (is_warn != 0) {
        if (code == 301) { return "unused variable wastes stack frame bytes"; }
        return "unspecified warning";
    }
    if (code == 1) { return "invalid CLI arguments or unreadable input file"; }
    if (code == 2) { return "failed to read or write file"; }
    if (code == 3) { return "compiler arena allocation or capacity error"; }

    if (code == 101) { return "unexpected or invalid character"; }
    if (code == 102) { return "unexpected token or syntax error"; }
    if (code == 103) { return "missing semicolon ';'"; }
    if (code == 104) { return "missing '(' or ')'"; }
    if (code == 105) { return "missing '{' or '}'"; }
    if (code == 106) { return "missing initial value in variable declaration"; }
    if (code == 107) { return "missing required entry point 'function main(): i64'"; }
    if (code == 108) { return "duplicate symbol name in the same scope"; }
    if (code == 109) { return "undefined variable or function"; }
    if (code == 110) { return "'break' or 'continue' used outside a loop"; }
    if (code == 111) { return "non-void function may finish without returning a value"; }
    if (code == 112) { return "too many function parameters (max 6)"; }
    if (code == 113) { return "identifier too long (> 31 bytes) or integer literal overflow"; }
    if (code == 114) { return "'function main' must take zero parameters and return 'i64'"; }
    if (code == 115) { return "missing '[' or ']'"; }
    if (code == 116) { return "invalid array length (must be positive constant >= 1)"; }
    if (code == 117) { return "nested arrays or array parameters/returns are not allowed"; }
    if (code == 118) { return "invalid array initializer"; }

    if (code == 201) { return "condition in 'if', 'while', or 'for' must have type 'bool'"; }
    if (code == 202) { return "operand type mismatch for operator"; }
    if (code == 203) { return "cannot reassign immutable 'const' variable"; }
    if (code == 204) { return "integer literal out of range for type 'u8'"; }
    if (code == 205) { return "'void' cannot be used as a variable or parameter type"; }
    if (code == 206) { return "function call argument count does not match signature"; }
    if (code == 207) { return "function call argument type does not match signature"; }
    if (code == 208) { return "return value type does not match function signature"; }
    if (code == 209) { return "'write(x);' requires an argument of type 'i64'"; }
    if (code == 210) { return "assigned expression type does not match variable type"; }
    if (code == 211) { return "'void' function call cannot be used as a value"; }
    if (code == 212) { return "return value presence does not match function return type"; }
    if (code == 213) { return "array element type cannot be 'void'"; }
    if (code == 214) { return "array initializer length does not match declared length"; }
    if (code == 215) { return "array initializer element type does not match array element type"; }
    if (code == 216) { return "array index must have type 'i64'"; }
    if (code == 217) { return "cannot index non-array symbol or use array name as a value"; }
    if (code == 218) { return "cannot assign to element of immutable 'const' array"; }
    if (code == 219) { return "built-in function argument count or type mismatch"; }

    if (code == 301) { return "constant division by zero detected"; }
    if (code == 302) { return "constant modulo by zero detected"; }
    if (code == 303) { return "stack slot index out of bounds"; }
    if (code == 304) { return "function stack frame exceeds safety limit"; }
    if (code == 305) { return "constant array index out of bounds"; }
    if (code == 306) { return "static array total .bss size exceeds safety limit"; }

    if (code == 401) { return "stage ID chain mismatch (skipped, reordered, or tampered IR)"; }
    if (code == 402) { return "IR jump target label missing or invalid opcode"; }
    if (code == 403) { return "IR stack slot index exceeds function frame_slots"; }
    if (code == 404) { return "IR instruction operand type mismatch"; }
    if (code == 405) { return "non-void function missing terminal OP_RET in IR"; }
    if (code == 406) { return "disallowed opcode or syscall detected in IR"; }
    if (code == 407) { return "function stack frame exceeds verdict cap"; }
    if (code == 408) { return "invalid array id or out-of-bounds static array in IR"; }

    return "unspecified diagnostic";
}

function diag_get_hint(code: i64, is_warn: i64): str {
    if (is_warn != 0) {
        if (code == 301) { return "remove this variable or read it in an expression"; }
        return "";
    }
    if (code == 1) { return "usage: assay <input.asy> <output> [--dump-ir] [--no-color] [--elf64]"; }
    if (code == 103) { return "every statement in Assay must end with ';'"; }
    if (code == 104) { return "conditions in 'if', 'while', and 'for' must be wrapped in '( )'"; }
    if (code == 105) { return "blocks in functions, 'if', 'else', 'while', and 'for' require '{ }'"; }
    if (code == 106) { return "Assay requires both type and value: var x: i64 = 0;"; }
    if (code == 107) { return "add: function main(): i64 { return 0; }"; }
    if (code == 111) { return "ensure every branch ends with 'return <expr>;'"; }
    if (code == 114) { return "signature must be exactly: function main(): i64"; }
    if (code == 201) { return "use a comparison like 'x > 0' instead of an integer"; }
    if (code == 203) { return "declare the variable with 'var' if it needs to change"; }
    if (code == 204) { return "use a value in 0..255, or change the type to 'i64'"; }
    if (code == 209) { return "only 'i64' values are supported by write()"; }
    if (code == 212) { return "non-void functions need 'return <expr>;'; void uses 'return;'"; }
    if (code == 401) { return "IR or metadata changed after an earlier checker signed it"; }
    return "";
}

function diag_put_card_bar(): void {
    diag_esc_seq(2);
    diag_put_utf8_3(226, 148, 130);
    write_byte(32);
    write_byte(32);
    diag_esc_seq(0);
    return;
}

function diag_put_card_bar_nl(): void {
    diag_esc_seq(2);
    diag_put_utf8_3(226, 148, 130);
    diag_esc_seq(0);
    io_put_nl();
    return;
}

function diag_print_card(code: i64, stage: i64, line: i64, col: i64, len: i64, is_warn: i64): void {
    // Visible header width (inner target = 62, matching stage0 card layout)
    var used: i64 = diag_stage_name_len(stage) + 8; // "[" + stage + "] " + "E" + 3 digits + " "
    var has_loc: bool = line > 0;
    var in_idx: i64 = g_state[1];
    var bstart: i64 = 0;
    var blen: i64 = 0;
    if (has_loc) {
        if (in_idx > 0) {
            bstart = diag_basename_start(in_idx);
            blen = arg_len(in_idx) - bstart;
        }
        used = used + blen + diag_u64_len(line) + diag_u64_len(col) + 4; // " " + ":" + ":" + " "
    }

    var dashes: i64 = 62 - used;
    if (dashes < 2) { dashes = 2; }
    var bot_dashes: i64 = used + dashes + 2;

    // Top border: ╭─[STAGE] E### ─── file:line:col ─╮
    diag_esc_seq(2);
    diag_put_utf8_3(226, 149, 173); // ╭
    diag_put_utf8_3(226, 148, 128); // ─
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
    diag_put_u64_zpad3(code);
    diag_esc_seq(0);
    diag_esc_seq(2);
    write_byte(32);
    diag_put_utf8_h_rep(dashes);
    if (has_loc) {
        write_byte(32);
        if (in_idx > 0) {
            diag_put_basename(in_idx, bstart);
        }
        write_byte(58);
        io_put_u64(line);
        write_byte(58);
        io_put_u64(col);
        write_byte(32);
    }
    diag_put_utf8_3(226, 148, 128); // ─
    diag_put_utf8_3(226, 149, 174); // ╮
    diag_esc_seq(0);
    io_put_nl();

    // Message line: │  <msg>
    diag_put_card_bar();
    diag_put_str(diag_get_msg(code, is_warn));
    io_put_nl();

    // Source snippet (1 context line + target line + caret underline)
    if (has_loc && g_state[0] > 0) {
        var tstart: i64 = diag_src_line_start(line);
        if (tstart >= 0) {
            diag_put_card_bar_nl();

            if (line > 1) {
                var cstart: i64 = diag_src_line_start(line - 1);
                if (cstart >= 0) {
                    var clen: i64 = diag_src_line_len(cstart);
                    diag_esc_seq(2);
                    diag_put_utf8_3(226, 148, 130);
                    write_byte(32);
                    diag_put_u64_pad(line - 1, 3);
                    write_byte(32);
                    diag_put_utf8_3(226, 148, 130);
                    write_byte(32);
                    diag_put_src_line(cstart, clen);
                    diag_esc_seq(0);
                    io_put_nl();
                }
            }

            var tlen: i64 = diag_src_line_len(tstart);
            diag_esc_seq(2);
            diag_put_utf8_3(226, 148, 130);
            write_byte(32);
            diag_esc_seq(0);
            diag_put_u64_pad(line, 3);
            diag_put_gutter();
            diag_put_src_line(tstart, tlen);
            io_put_nl();

            // Underline row: │     │ <spaces>^^^
            diag_esc_seq(2);
            diag_put_utf8_3(226, 148, 130);
            diag_put_repeat(32, 5);
            diag_put_utf8_3(226, 148, 130);
            write_byte(32);
            diag_esc_seq(0);
            if (col > 1) {
                diag_put_repeat(32, col - 1);
            }
            if (is_warn == 0) {
                diag_esc_seq(1);
            } else {
                diag_esc_seq(4);
            }
            var caret_len: i64 = len;
            if (caret_len <= 0) { caret_len = 1; }
            diag_put_repeat(94, caret_len);
            diag_esc_seq(0);
            io_put_nl();
        }
    }

    // Optional hint line
    var hint: str = diag_get_hint(code, is_warn);
    if (str_len(hint) > 0) {
        diag_put_card_bar_nl();
        diag_put_card_bar();
        diag_esc_seq(5);
        diag_put_str("hint: ");
        diag_esc_seq(0);
        diag_put_str(hint);
        io_put_nl();
    }

    // Bottom border: ╰───...───╯
    diag_esc_seq(2);
    diag_put_utf8_3(226, 149, 176); // ╰
    diag_put_utf8_h_rep(bot_dashes);
    diag_put_utf8_3(226, 149, 175); // ╯
    diag_esc_seq(0);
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
        var fsid: i64 = func_get(i * 8 + 0);
        var nlen: i64 = cc_hi(sym_get(fsid * 8 + 6));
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
        var fsid2: i64 = func_get(i * 8 + 0);
        var packed_name: i64 = sym_get(fsid2 * 8 + 6);
        var noff: i64 = cc_lo(packed_name);
        var nlen2: i64 = cc_hi(packed_name);

        write_byte(32); write_byte(32);
        io_put_src_slice(noff, nlen2);
        if (nlen2 < col_w) {
            diag_put_repeat(32, col_w - nlen2);
        }

        diag_put_gutter();
        diag_put_u64_pad(mrep_get(b + 0), 5);
        write_byte(32); write_byte(66);

        diag_put_gutter();
        diag_put_u64_pad(mrep_get(b + 1), 5);
        write_byte(32); write_byte(66);

        diag_put_gutter();
        diag_put_u64_pad(mrep_get(b + 2), 5);
        write_byte(32); write_byte(66);

        diag_put_gutter();
        if (mrep_get(b + 3) == 0) {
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
