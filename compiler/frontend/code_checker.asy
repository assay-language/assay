// Assay v0.2 Self-Hosted Compiler — Stage 14: Code Checker (Lexer, Parser, Scopes, ID1)
// Produces tokens_buf, ast_buf, sym_buf, g_state[16] (ID1), g_state[19] (stage1_status).
//
// g_state extra slots used by code_checker:
//   35 cc_loop_depth   36 cc_overflow   37 cc_prev_line   38 cc_prev_col   39 cc_prev_len
//
// Token entry (4 i64 at i*4):
//   0 kind   1 (line<<32)|col   2 (off<<32)|len   3 val
//
// AST entry (8 i64 at id*8):
//   0 kind   1 type   2 line   3 col   4 len   5 pack(c0,c1)   6 pack(c2,next)   7 val
//
// Symbol entry (8 i64 at id*8):
//   0 kind   1 type   2 slot   3 scope   4 func   5 flags   6 pack(noff,nlen)   7 pack(arrlen,ast)

// ---- Low-level helpers ----

function cc_u8_to_i64(b: u8): i64 {
    var v: i64 = 0;
    if ((b & 128) != 0) { v = v | 128; }
    if ((b & 64) != 0) { v = v | 64; }
    if ((b & 32) != 0) { v = v | 32; }
    if ((b & 16) != 0) { v = v | 16; }
    if ((b & 8) != 0) { v = v | 8; }
    if ((b & 4) != 0) { v = v | 4; }
    if ((b & 2) != 0) { v = v | 2; }
    if ((b & 1) != 0) { v = v | 1; }
    return v;
}

function cc_src_byte(idx: i64): i64 {
    if (idx < 0 || idx >= g_state[0]) {
        return 0;
    }
    return cc_u8_to_i64(src_get_u8(idx));
}

function cc_pack(a: i64, b: i64): i64 {
    var ua: i64 = (a + 1) & 4294967295;
    var ub: i64 = (b + 1) & 4294967295;
    return ua | (ub << 32);
}

function cc_lo(p: i64): i64 {
    return (p & 4294967295) - 1;
}

function cc_hi(p: i64): i64 {
    return ((p >> 32) & 4294967295) - 1;
}

function cc_is_alpha(c: i64): bool {
    return (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95;
}

function cc_is_digit(c: i64): bool {
    return c >= 48 && c <= 57;
}

function cc_is_alnum(c: i64): bool {
    return cc_is_alpha(c) || cc_is_digit(c);
}

// ---- Keyword recognition (length-bucketed, zero string literals) ----

function cc_kw_match2(off: i64, c0: i64, c1: i64): bool {
    return cc_src_byte(off) == c0 && cc_src_byte(off + 1) == c1;
}

function cc_kw_match3(off: i64, c0: i64, c1: i64, c2: i64): bool {
    return cc_src_byte(off) == c0 && cc_src_byte(off + 1) == c1 && cc_src_byte(off + 2) == c2;
}

function cc_kw_match4(off: i64, c0: i64, c1: i64, c2: i64, c3: i64): bool {
    return cc_src_byte(off) == c0 && cc_src_byte(off + 1) == c1 &&
           cc_src_byte(off + 2) == c2 && cc_src_byte(off + 3) == c3;
}

function cc_kw_match5(off: i64, c0: i64, c1: i64, c2: i64, c3: i64, c4: i64): bool {
    return cc_kw_match4(off, c0, c1, c2, c3) && cc_src_byte(off + 4) == c4;
}

function cc_keyword_kind(off: i64, len: i64): i64 {
    if (len == 2) {
        if (cc_kw_match2(off, 105, 102)) { return 14; } // if
        if (cc_kw_match2(off, 117, 56)) { return 23; }  // u8
        return 1;
    }
    if (len == 3) {
        if (cc_kw_match3(off, 118, 97, 114)) { return 11; } // var
        if (cc_kw_match3(off, 102, 111, 114)) { return 28; } // for
        if (cc_kw_match3(off, 105, 54, 52)) { return 22; }  // i64
        if (cc_kw_match3(off, 115, 116, 114)) { return 27; } // str
        return 1;
    }
    if (len == 4) {
        if (cc_kw_match4(off, 101, 108, 115, 101)) { return 15; } // else
        if (cc_kw_match4(off, 116, 114, 117, 101)) { return 20; } // true
        if (cc_kw_match4(off, 98, 111, 111, 108)) { return 24; }  // bool
        if (cc_kw_match4(off, 118, 111, 105, 100)) { return 25; } // void
        return 1;
    }
    if (len == 5) {
        if (cc_kw_match5(off, 99, 111, 110, 115, 116)) { return 12; }  // const
        if (cc_kw_match5(off, 119, 104, 105, 108, 101)) { return 16; } // while
        if (cc_kw_match5(off, 98, 114, 101, 97, 107)) { return 17; }   // break
        if (cc_kw_match5(off, 119, 114, 105, 116, 101)) { return 19; } // write
        if (cc_kw_match5(off, 102, 97, 108, 115, 101)) { return 21; }  // false
        if (cc_kw_match5(off, 97, 114, 114, 97, 121)) { return 26; }   // array
        return 1;
    }
    if (len == 6) {
        if (cc_kw_match4(off, 114, 101, 116, 117) && cc_kw_match2(off + 4, 114, 110)) { return 13; } // return
        return 1;
    }
    if (len == 8) {
        // function / continue
        if (cc_kw_match4(off, 102, 117, 110, 99) && cc_kw_match4(off + 4, 116, 105, 111, 110)) {
            return 10;
        }
        if (cc_kw_match4(off, 99, 111, 110, 116) && cc_kw_match4(off + 4, 105, 110, 117, 101)) {
            return 18;
        }
        return 1;
    }
    return 1;
}

// ---- Token emitter & accessors ----

function cc_emit_tok(kind: i64, line: i64, col: i64, off: i64, len: i64, val: i64): bool {
    var idx: i64 = g_state[5];
    var b: i64 = idx * 4;
    if (!tok_set(b + 0, kind)) { g_state[36] = 1; diag_add_error(3, 0, line, col, len); return false; }
    tok_set(b + 1, cc_pack(line, col));
    tok_set(b + 2, cc_pack(off, len));
    tok_set(b + 3, val);
    g_state[5] = idx + 1;
    return true;
}

function tk_kind(i: i64): i64 {
    if (i < 0 || i >= g_state[5]) { return 0; }
    return tok_get(i * 4 + 0);
}

function tk_line(i: i64): i64 {
    if (i < 0 || i >= g_state[5]) { return 1; }
    return cc_lo(tok_get(i * 4 + 1));
}

function tk_col(i: i64): i64 {
    if (i < 0 || i >= g_state[5]) { return 1; }
    return cc_hi(tok_get(i * 4 + 1));
}

function tk_off(i: i64): i64 {
    if (i < 0 || i >= g_state[5]) { return 0; }
    return cc_lo(tok_get(i * 4 + 2));
}

function tk_len(i: i64): i64 {
    if (i < 0 || i >= g_state[5]) { return 0; }
    return cc_hi(tok_get(i * 4 + 2));
}

function tk_val(i: i64): i64 {
    if (i < 0 || i >= g_state[5]) { return 0; }
    return tok_get(i * 4 + 3);
}

// ---- Lexer ----

function cc_lex(): bool {
    var pos: i64 = 0;
    var slen: i64 = g_state[0];
    var line: i64 = 1;
    var col: i64 = 1;

    while (pos < slen) {
        var c: i64 = cc_src_byte(pos);

        // Whitespace
        if (c == 32 || c == 9 || c == 13) {
            pos = pos + 1;
            col = col + 1;
            continue;
        }
        if (c == 10) {
            pos = pos + 1;
            line = line + 1;
            col = 1;
            continue;
        }

        // Single-line comment //
        if (c == 47 && pos + 1 < slen && cc_src_byte(pos + 1) == 47) {
            pos = pos + 2;
            col = col + 2;
            while (pos < slen && cc_src_byte(pos) != 10) {
                pos = pos + 1;
                col = col + 1;
            }
            continue;
        }

        // Identifier or keyword
        if (cc_is_alpha(c)) {
            var start: i64 = pos;
            var scol: i64 = col;
            while (pos < slen && cc_is_alnum(cc_src_byte(pos))) {
                pos = pos + 1;
                col = col + 1;
            }
            var tlen: i64 = pos - start;
            var kw: i64 = cc_keyword_kind(start, tlen);
            if (!cc_emit_tok(kw, line, scol, start, tlen, 0)) { return false; }
            continue;
        }

        // Decimal integer literal
        if (cc_is_digit(c)) {
            var nstart: i64 = pos;
            var ncol: i64 = col;
            var val: i64 = 0;
            while (pos < slen && cc_is_digit(cc_src_byte(pos))) {
                val = val * 10 + (cc_src_byte(pos) - 48);
                pos = pos + 1;
                col = col + 1;
            }
            if (!cc_emit_tok(2, line, ncol, nstart, pos - nstart, val)) { return false; }
            continue;
        }

        // String literal "..." (escapes: \n, \\, \")
        if (c == 34) {
            var sstart: i64 = pos;
            var sscol: i64 = col;
            var closed: bool = false;
            pos = pos + 1;
            col = col + 1;
            while (pos < slen) {
                var sc: i64 = cc_src_byte(pos);
                if (sc == 10) {
                    break;
                }
                if (sc == 34) {
                    pos = pos + 1;
                    col = col + 1;
                    closed = true;
                    break;
                }
                if (sc == 92) {
                    if (pos + 1 >= slen) {
                        diag_add_error(101, 1, line, col, 1);
                        pos = pos + 1;
                        col = col + 1;
                        break;
                    }
                    var esc: i64 = cc_src_byte(pos + 1);
                    if (esc != 110 && esc != 92 && esc != 34) {
                        diag_add_error(101, 1, line, col, 2);
                    }
                    pos = pos + 2;
                    col = col + 2;
                    continue;
                }
                pos = pos + 1;
                col = col + 1;
            }
            if (!closed) {
                diag_add_error(101, 1, line, sscol, pos - sstart);
                continue;
            }
            if (!cc_emit_tok(3, line, sscol, sstart, pos - sstart, 0)) { return false; }
            continue;
        }

        // Two-character operators
        var c2: i64 = 0;
        if (pos + 1 < slen) { c2 = cc_src_byte(pos + 1); }

        if (c == 61 && c2 == 61) {
            if (!cc_emit_tok(53, line, col, pos, 2, 0)) { return false; }
            pos = pos + 2; col = col + 2; continue;
        }
        if (c == 33 && c2 == 61) {
            if (!cc_emit_tok(54, line, col, pos, 2, 0)) { return false; }
            pos = pos + 2; col = col + 2; continue;
        }
        if (c == 60 && c2 == 61) {
            if (!cc_emit_tok(56, line, col, pos, 2, 0)) { return false; }
            pos = pos + 2; col = col + 2; continue;
        }
        if (c == 62 && c2 == 61) {
            if (!cc_emit_tok(58, line, col, pos, 2, 0)) { return false; }
            pos = pos + 2; col = col + 2; continue;
        }
        if (c == 60 && c2 == 60) {
            if (!cc_emit_tok(68, line, col, pos, 2, 0)) { return false; }
            pos = pos + 2; col = col + 2; continue;
        }
        if (c == 62 && c2 == 62) {
            if (!cc_emit_tok(69, line, col, pos, 2, 0)) { return false; }
            pos = pos + 2; col = col + 2; continue;
        }
        if (c == 38 && c2 == 38) {
            if (!cc_emit_tok(59, line, col, pos, 2, 0)) { return false; }
            pos = pos + 2; col = col + 2; continue;
        }
        if (c == 124 && c2 == 124) {
            if (!cc_emit_tok(60, line, col, pos, 2, 0)) { return false; }
            pos = pos + 2; col = col + 2; continue;
        }

        // Single-character tokens
        var kind: i64 = 0;
        if (c == 40) { kind = 40; }       // (
        if (c == 41) { kind = 41; }       // )
        if (c == 123) { kind = 42; }      // {
        if (c == 125) { kind = 43; }      // }
        if (c == 58) { kind = 44; }       // :
        if (c == 59) { kind = 45; }       // ;
        if (c == 44) { kind = 46; }       // ,
        if (c == 61) { kind = 47; }       // =
        if (c == 43) { kind = 48; }       // +
        if (c == 45) { kind = 49; }       // -
        if (c == 42) { kind = 50; }       // *
        if (c == 47) { kind = 51; }       // /
        if (c == 37) { kind = 52; }       // %
        if (c == 60) { kind = 55; }       // <
        if (c == 62) { kind = 57; }       // >
        if (c == 33) { kind = 61; }       // !
        if (c == 91) { kind = 62; }       // [
        if (c == 93) { kind = 63; }       // ]
        if (c == 38) { kind = 64; }       // &
        if (c == 124) { kind = 65; }      // |
        if (c == 94) { kind = 66; }       // ^
        if (c == 126) { kind = 67; }      // ~

        if (kind == 0) {
            diag_add_error(101, 1, line, col, 1);
            pos = pos + 1;
            col = col + 1;
            continue;
        }
        if (!cc_emit_tok(kind, line, col, pos, 1, 0)) { return false; }
        pos = pos + 1;
        col = col + 1;
    }

    return cc_emit_tok(0, line, col, pos, 0, 0);
}

// ---- AST helpers ----

function ast_alloc(kind: i64, line: i64, col: i64, len: i64): i64 {
    var id: i64 = g_state[6];
    var b: i64 = id * 8;
    if (!ast_set(b + 7, 0)) {
        g_state[36] = 1;
        diag_add_error(3, 0, line, col, len);
        return 0 - 1;
    }
    if (!ast_set(b + 0, kind)) { return 0 - 1; }
    if (!ast_set(b + 1, 0)) { return 0 - 1; }
    if (!ast_set(b + 2, line)) { return 0 - 1; }
    if (!ast_set(b + 3, col)) { return 0 - 1; }
    if (!ast_set(b + 4, len)) { return 0 - 1; }
    if (!ast_set(b + 5, cc_pack(0 - 1, 0 - 1))) { return 0 - 1; }
    if (!ast_set(b + 6, cc_pack(0 - 1, 0 - 1))) { return 0 - 1; }
    g_state[6] = id + 1;
    return id;
}

function ast_kind(id: i64): i64 { return ast_get(id * 8 + 0); }
function ast_type(id: i64): i64 { return ast_get(id * 8 + 1); }
function ast_line(id: i64): i64 { return ast_get(id * 8 + 2); }
function ast_col(id: i64): i64 { return ast_get(id * 8 + 3); }
function ast_len(id: i64): i64 { return ast_get(id * 8 + 4); }
function ast_c0(id: i64): i64 { return cc_lo(ast_get(id * 8 + 5)); }
function ast_c1(id: i64): i64 { return cc_hi(ast_get(id * 8 + 5)); }
function ast_c2(id: i64): i64 { return cc_lo(ast_get(id * 8 + 6)); }
function ast_next(id: i64): i64 { return cc_hi(ast_get(id * 8 + 6)); }
function ast_val(id: i64): i64 { return ast_get(id * 8 + 7); }

function ast_set_type(id: i64, t: i64): void { if (!ast_set(id * 8 + 1, t)) { g_state[36] = 1; } return; }
function ast_set_val(id: i64, v: i64): void { if (!ast_set(id * 8 + 7, v)) { g_state[36] = 1; } return; }

function ast_set_c0(id: i64, c: i64): void {
    var b: i64 = id * 8 + 5;
    if (!ast_set(b, cc_pack(c, cc_hi(ast_get(b))))) { g_state[36] = 1; }
    return;
}

function ast_set_c1(id: i64, c: i64): void {
    var b: i64 = id * 8 + 5;
    if (!ast_set(b, cc_pack(cc_lo(ast_get(b)), c))) { g_state[36] = 1; }
    return;
}

function ast_set_c2(id: i64, c: i64): void {
    var b: i64 = id * 8 + 6;
    if (!ast_set(b, cc_pack(c, cc_hi(ast_get(b))))) { g_state[36] = 1; }
    return;
}

function ast_set_next(id: i64, n: i64): void {
    var b: i64 = id * 8 + 6;
    if (!ast_set(b, cc_pack(cc_lo(ast_get(b)), n))) { g_state[36] = 1; }
    return;
}

// ---- Parser cursor helpers ----

function cc_peek(): i64 {
    return tk_kind(g_state[32]);
}

function cc_advance(): i64 {
    var p: i64 = g_state[32];
    g_state[37] = tk_line(p);
    g_state[38] = tk_col(p);
    g_state[39] = tk_len(p);
    if (tk_kind(p) != 0) {
        g_state[32] = p + 1;
    }
    return p;
}

function cc_expect(kind: i64, err_code: i64): bool {
    if (cc_peek() == kind) {
        cc_advance();
        return true;
    }
    var p: i64 = g_state[32];
    diag_add_error(err_code, 1, tk_line(p), tk_col(p), tk_len(p));
    return false;
}

function cc_parse_type(): i64 {
    var k: i64 = cc_peek();
    if (k == 22) { cc_advance(); return 1; } // i64
    if (k == 23) { cc_advance(); return 2; } // u8
    if (k == 24) { cc_advance(); return 3; } // bool
    if (k == 25) { cc_advance(); return 0; } // void
    if (k == 27) { cc_advance(); return 4; } // str
    var p: i64 = g_state[32];
    diag_add_error(104, 1, tk_line(p), tk_col(p), tk_len(p));
    return 0 - 1;
}

// ---- Built-in name lookup (negative sentinel IDs) ----

function cc_find_builtin(off: i64, len: i64): i64 {
    if (len == 4 && cc_kw_match4(off, 109, 109, 97, 112)) {
        return 0 - 114; // mmap
    }
    if (len == 6 && cc_kw_match3(off, 109, 117, 110) && cc_kw_match3(off + 3, 109, 97, 112)) {
        return 0 - 115; // munmap
    }
    if (len == 7 && cc_kw_match4(off, 97, 114, 103, 95) && cc_kw_match3(off + 4, 108, 101, 110)) {
        return 0 - 101; // arg_len
    }
    if (len == 7 && cc_kw_match4(off, 115, 116, 114, 95) && cc_kw_match3(off + 4, 108, 101, 110)) {
        return 0 - 109; // str_len
    }
    if (len == 7 && cc_kw_match4(off, 108, 111, 97, 100) && cc_kw_match3(off + 4, 95, 117, 56)) {
        return 0 - 116; // load_u8
    }
    if (len == 7 && cc_kw_match4(off, 115, 121, 115, 99) && cc_kw_match3(off + 4, 97, 108, 108)) {
        return 0 - 120; // syscall
    }
    if (len == 8 && cc_kw_match4(off, 97, 114, 103, 95) && cc_kw_match4(off + 4, 98, 121, 116, 101)) {
        return 0 - 102; // arg_byte
    }
    if (len == 8 && cc_kw_match4(off, 115, 116, 114, 95) && cc_kw_match4(off + 4, 98, 121, 116, 101)) {
        return 0 - 110; // str_byte
    }
    if (len == 8 && cc_kw_match4(off, 115, 116, 111, 114) && cc_kw_match4(off + 4, 101, 95, 117, 56)) {
        return 0 - 117; // store_u8
    }
    if (len == 8 && cc_kw_match4(off, 108, 111, 97, 100) && cc_kw_match4(off + 4, 95, 105, 54, 52)) {
        return 0 - 118; // load_i64
    }
    if (len == 9 && cc_kw_match5(off, 115, 116, 111, 114, 101) && cc_kw_match4(off + 5, 95, 105, 54, 52)) {
        return 0 - 119; // store_i64
    }
    if (len == 9) {
        if (cc_kw_match4(off, 97, 114, 103, 95) && cc_kw_match5(off + 4, 99, 111, 117, 110, 116)) {
            return 0 - 100; // arg_count
        }
        if (cc_kw_match5(off, 102, 105, 108, 101, 95) && cc_kw_match4(off + 5, 114, 101, 97, 100)) {
            return 0 - 105; // file_read
        }
    }
    if (len == 10) {
        if (cc_kw_match5(off, 102, 105, 108, 101, 95) && cc_kw_match5(off + 5, 119, 114, 105, 116, 101)) {
            return 0 - 106; // file_write
        }
        if (cc_kw_match5(off, 102, 105, 108, 101, 95) && cc_kw_match5(off + 5, 99, 108, 111, 115, 101)) {
            return 0 - 107; // file_close
        }
        if (cc_kw_match5(off, 119, 114, 105, 116, 101) && cc_kw_match5(off + 5, 95, 98, 121, 116, 101)) {
            return 0 - 108; // write_byte
        }
    }
    if (len == 14 && cc_kw_match5(off, 102, 105, 108, 101, 95) &&
        cc_kw_match5(off + 5, 111, 112, 101, 110, 95) &&
        cc_kw_match4(off + 10, 114, 101, 97, 100)) {
        return 0 - 103; // file_open_read
    }
    if (len == 15 && cc_kw_match5(off, 102, 105, 108, 101, 95) &&
        cc_kw_match5(off + 5, 111, 112, 101, 110, 95) &&
        cc_kw_match5(off + 10, 119, 114, 105, 116, 101)) {
        return 0 - 104; // file_open_write
    }
    if (len == 18 && cc_kw_match5(off, 102, 105, 108, 101, 95) &&
        cc_kw_match5(off + 5, 111, 112, 101, 110, 95) &&
        cc_kw_match4(off + 10, 114, 101, 97, 100) &&
        cc_kw_match4(off + 14, 95, 115, 116, 114)) {
        return 0 - 112; // file_open_read_str
    }
    if (len == 19 && cc_kw_match5(off, 102, 105, 108, 101, 95) &&
        cc_kw_match5(off + 5, 111, 112, 101, 110, 95) &&
        cc_kw_match5(off + 10, 119, 114, 105, 116, 101) &&
        cc_kw_match4(off + 15, 95, 115, 116, 114)) {
        return 0 - 113; // file_open_write_str
    }
    return 0;
}

// ---- Symbol table helpers ----

function sym_add(kind: i64, ty: i64, scope: i64, func: i64, name_pair: i64, extra_pair: i64): i64 {
    var id: i64 = g_state[8];
    var b: i64 = id * 8;
    if (!sym_set(b + 7, extra_pair)) {
        g_state[36] = 1;
        diag_add_error(3, 0, 1, 1, 0);
        return 0 - 1;
    }
    if (!sym_set(b + 0, kind)) { return 0 - 1; }
    if (!sym_set(b + 1, ty)) { return 0 - 1; }
    if (!sym_set(b + 2, 0)) { return 0 - 1; }
    if (!sym_set(b + 3, scope)) { return 0 - 1; }
    if (!sym_set(b + 4, func)) { return 0 - 1; }
    if (!sym_set(b + 5, 0)) { return 0 - 1; }
    if (!sym_set(b + 6, name_pair)) { return 0 - 1; }
    g_state[8] = id + 1;
    return id;
}

function sym_set_flags(id: i64, flags: i64): void {
    if (id >= 0) {
        if (!sym_set(id * 8 + 5, flags)) { g_state[36] = 1; }
    }
    return;
}

function sym_find_in_scope(off: i64, len: i64, scope: i64, func: i64): i64 {
    var i: i64 = g_state[8] - 1;
    while (i >= 0) {
        var b: i64 = i * 8;
        if (sym_get(b + 3) == scope && sym_get(b + 4) == func) {
            var np: i64 = sym_get(b + 6);
            if (cc_hi(np) == len && mem_eq_src(cc_lo(np), off, len)) {
                return i;
            }
        }
        i = i - 1;
    }
    return 0 - 1;
}

function sym_lookup(off: i64, len: i64, func: i64): i64 {
    var i: i64 = g_state[8] - 1;
    while (i >= 0) {
        var b: i64 = i * 8;
        if (sym_get(b + 3) == 0 || sym_get(b + 4) == func) {
            var np: i64 = sym_get(b + 6);
            if (cc_hi(np) == len && mem_eq_src(cc_lo(np), off, len)) {
                return i;
            }
        }
        i = i - 1;
    }
    return 0 - 1;
}

// ---- Recursive-descent expressions ----

function cc_parse_args(): i64 {
    var head: i64 = 0 - 1;
    var tail: i64 = 0 - 1;
    if (cc_peek() == 41) {
        return head;
    }
    while (true) {
        var arg: i64 = cc_parse_expr();
        if (arg < 0) { return 0 - 1; }
        if (head < 0) { head = arg; } else { ast_set_next(tail, arg); }
        tail = arg;
        if (cc_peek() == 46) {
            cc_advance();
            continue;
        }
        break;
    }
    return head;
}

function cc_parse_primary(): i64 {
    var p: i64 = g_state[32];
    var k: i64 = tk_kind(p);
    var line: i64 = tk_line(p);
    var col: i64 = tk_col(p);
    var len: i64 = tk_len(p);

    if (k == 2) {
        cc_advance();
        var n: i64 = ast_alloc(20, line, col, len);
        if (n < 0) { return 0 - 1; }
        ast_set_val(n, tk_val(p));
        return n;
    }
    if (k == 20 || k == 21) {
        cc_advance();
        var nb: i64 = ast_alloc(21, line, col, len);
        if (nb < 0) { return 0 - 1; }
        if (k == 20) { ast_set_val(nb, 1); } else { ast_set_val(nb, 0); }
        return nb;
    }
    if (k == 3) {
        cc_advance();
        var ns: i64 = ast_alloc(29, line, col, len);
        if (ns < 0) { return 0 - 1; }
        ast_set_val(ns, cc_pack(tk_off(p), len));
        return ns;
    }
    if (k == 40) {
        cc_advance();
        var inner: i64 = cc_parse_expr();
        cc_expect(41, 102);
        return inner;
    }
    if (k == 62) {
        // Array literal [a, b, c] or fill [val; N]
        cc_advance();
        var first: i64 = cc_parse_expr();
        if (first < 0) { return 0 - 1; }
        if (cc_peek() == 45) {
            cc_advance();
            var cnt_tok: i64 = cc_advance();
            var fill_n: i64 = tk_val(cnt_tok);
            cc_expect(63, 102);
            var af: i64 = ast_alloc(28, line, col, len);
            if (af < 0) { return 0 - 1; }
            ast_set_c0(af, first);
            ast_set_val(af, fill_n);
            return af;
        }
        var tail: i64 = first;
        var count: i64 = 1;
        while (cc_peek() == 46) {
            cc_advance();
            if (cc_peek() == 63) { break; }
            var el: i64 = cc_parse_expr();
            if (el < 0) { return 0 - 1; }
            ast_set_next(tail, el);
            tail = el;
            count = count + 1;
        }
        cc_expect(63, 102);
        var ai: i64 = ast_alloc(27, line, col, len);
        if (ai < 0) { return 0 - 1; }
        ast_set_c0(ai, first);
        ast_set_val(ai, count);
        return ai;
    }
    if (k == 1) {
        cc_advance();
        var off: i64 = tk_off(p);
        if (cc_peek() == 40) {
            cc_advance();
            var args: i64 = cc_parse_args();
            cc_expect(41, 102);
            var cn: i64 = ast_alloc(25, line, col, len);
            if (cn < 0) { return 0 - 1; }
            ast_set_c0(cn, args);
            ast_set_val(cn, cc_pack(off, len));
            return cn;
        }
        if (cc_peek() == 62) {
            cc_advance();
            var idx_e: i64 = cc_parse_expr();
            cc_expect(63, 102);
            var in_node: i64 = ast_alloc(26, line, col, len);
            if (in_node < 0) { return 0 - 1; }
            ast_set_c0(in_node, idx_e);
            ast_set_val(in_node, cc_pack(off, len));
            return in_node;
        }
        var idn: i64 = ast_alloc(22, line, col, len);
        if (idn < 0) { return 0 - 1; }
        ast_set_val(idn, cc_pack(off, len));
        return idn;
    }

    diag_add_error(102, 1, line, col, len);
    cc_advance();
    return 0 - 1;
}

function cc_parse_unary(): i64 {
    var k: i64 = cc_peek();
    if (k == 49 || k == 61 || k == 67) {
        var p: i64 = cc_advance();
        var sub: i64 = cc_parse_unary();
        if (sub < 0) { return 0 - 1; }
        var u: i64 = ast_alloc(23, tk_line(p), tk_col(p), tk_len(p));
        if (u < 0) { return 0 - 1; }
        ast_set_c0(u, sub);
        ast_set_val(u, k);
        return u;
    }
    return cc_parse_primary();
}

function cc_prec(k: i64): i64 {
    if (k == 60) { return 1; }                          // ||
    if (k == 59) { return 2; }                          // &&
    if (k == 65) { return 3; }                          // |
    if (k == 66) { return 4; }                          // ^
    if (k == 64) { return 5; }                          // &
    if (k == 53 || k == 54) { return 6; }               // == !=
    if (k == 55 || k == 56 || k == 57 || k == 58) { return 7; } // < <= > >=
    if (k == 68 || k == 69) { return 8; }               // << >>
    if (k == 48 || k == 49) { return 9; }               // + -
    if (k == 50 || k == 51 || k == 52) { return 10; }   // * / %
    return 0;
}

function cc_parse_bin(min_prec: i64): i64 {
    var lhs: i64 = cc_parse_unary();
    if (lhs < 0) { return 0 - 1; }
    while (true) {
        var op: i64 = cc_peek();
        var pr: i64 = cc_prec(op);
        if (pr == 0 || pr < min_prec) { break; }
        var p: i64 = cc_advance();
        var rhs: i64 = cc_parse_bin(pr + 1);
        if (rhs < 0) { return 0 - 1; }
        var bn: i64 = ast_alloc(24, tk_line(p), tk_col(p), tk_len(p));
        if (bn < 0) { return 0 - 1; }
        ast_set_c0(bn, lhs);
        ast_set_c1(bn, rhs);
        ast_set_val(bn, op);
        lhs = bn;
    }
    return lhs;
}

function cc_parse_expr(): i64 {
    return cc_parse_bin(1);
}

// ---- Statements & declarations ----

function cc_parse_block(): i64 {
    var p: i64 = g_state[32];
    var blk: i64 = ast_alloc(4, tk_line(p), tk_col(p), 1);
    if (blk < 0) { return 0 - 1; }
    if (!cc_expect(42, 102)) { return blk; }
    var head: i64 = 0 - 1;
    var tail: i64 = 0 - 1;
    while (cc_peek() != 43 && cc_peek() != 0 && g_state[36] == 0) {
        var st: i64 = cc_parse_stmt();
        if (st >= 0) {
            if (head < 0) { head = st; } else { ast_set_next(tail, st); }
            tail = st;
        }
    }
    cc_expect(43, 102);
    ast_set_c0(blk, head);
    return blk;
}

function cc_parse_var_decl(is_const: i64): i64 {
    var kw: i64 = cc_advance();
    var line: i64 = tk_line(kw);
    var col: i64 = tk_col(kw);
    var name_tok: i64 = g_state[32];
    if (!cc_expect(1, 102)) { return 0 - 1; }
    if (!cc_expect(44, 102)) { return 0 - 1; }

    var ty: i64 = 0;
    var arr_len: i64 = 0;
    if (cc_peek() == 26) {
        cc_advance();
        cc_expect(62, 102);
        ty = cc_parse_type();
        cc_expect(46, 102);
        var len_tok: i64 = cc_advance();
        arr_len = tk_val(len_tok);
        cc_expect(63, 102);
    } else {
        ty = cc_parse_type();
    }

    if (cc_peek() != 47) {
        diag_add_error(106, 1, line, col, tk_len(name_tok));
        if (cc_peek() == 45) { cc_advance(); }
        return 0 - 1;
    }
    cc_advance();
    var init_e: i64 = cc_parse_expr();
    cc_expect(45, 103);

    var n: i64 = ast_alloc(5, line, col, tk_len(name_tok));
    if (n < 0) { return 0 - 1; }
    ast_set_type(n, ty);
    ast_set_c0(n, init_e);
    ast_set_c1(n, arr_len);
    ast_set_c2(n, is_const);
    ast_set_val(n, cc_pack(tk_off(name_tok), tk_len(name_tok)));
    return n;
}

function cc_parse_stmt(): i64 {
    var k: i64 = cc_peek();
    var p: i64 = g_state[32];
    var line: i64 = tk_line(p);
    var col: i64 = tk_col(p);

    if (k == 11) { return cc_parse_var_decl(0); }
    if (k == 12) { return cc_parse_var_decl(1); }
    if (k == 42) { return cc_parse_block(); }

    if (k == 13) {
        cc_advance();
        var expr: i64 = 0 - 1;
        if (cc_peek() != 45) { expr = cc_parse_expr(); }
        cc_expect(45, 103);
        var rn: i64 = ast_alloc(11, line, col, 6);
        if (rn >= 0) { ast_set_c0(rn, expr); }
        return rn;
    }
    if (k == 17) {
        cc_advance();
        if (g_state[35] == 0) { diag_add_error(110, 1, line, col, 5); }
        cc_expect(45, 103);
        return ast_alloc(9, line, col, 5);
    }
    if (k == 18) {
        cc_advance();
        if (g_state[35] == 0) { diag_add_error(110, 1, line, col, 8); }
        cc_expect(45, 103);
        return ast_alloc(10, line, col, 8);
    }
    if (k == 19) {
        cc_advance();
        cc_expect(40, 102);
        var we: i64 = cc_parse_expr();
        cc_expect(41, 102);
        cc_expect(45, 103);
        var wn: i64 = ast_alloc(12, line, col, 5);
        if (wn >= 0) { ast_set_c0(wn, we); }
        return wn;
    }
    if (k == 14) {
        cc_advance();
        cc_expect(40, 102);
        var cond: i64 = cc_parse_expr();
        cc_expect(41, 102);
        var then_b: i64 = cc_parse_block();
        var else_b: i64 = 0 - 1;
        if (cc_peek() == 15) {
            cc_advance();
            if (cc_peek() == 14) { else_b = cc_parse_stmt(); }
            else { else_b = cc_parse_block(); }
        }
        var ifn: i64 = ast_alloc(7, line, col, 2);
        if (ifn >= 0) {
            ast_set_c0(ifn, cond);
            ast_set_c1(ifn, then_b);
            ast_set_c2(ifn, else_b);
        }
        return ifn;
    }
    if (k == 16) {
        cc_advance();
        cc_expect(40, 102);
        var wcond: i64 = cc_parse_expr();
        cc_expect(41, 102);
        g_state[35] = g_state[35] + 1;
        var wbody: i64 = cc_parse_block();
        g_state[35] = g_state[35] - 1;
        var whn: i64 = ast_alloc(8, line, col, 5);
        if (whn >= 0) {
            ast_set_c0(whn, wcond);
            ast_set_c1(whn, wbody);
        }
        return whn;
    }
    if (k == 28) {
        cc_advance();
        cc_expect(40, 102);
        // Optional init: ; | var/const decl | ident = expr; | ident[idx] = expr;
        var finit: i64 = 0 - 1;
        var ik: i64 = cc_peek();
        if (ik == 45) {
            cc_advance();
        } else {
            if (ik == 11 || ik == 12) {
                var fisc: i64 = 0;
                if (ik == 12) { fisc = 1; }
                finit = cc_parse_var_decl(fisc);
            } else {
                var ip: i64 = g_state[32];
                var iline: i64 = tk_line(ip);
                var icol: i64 = tk_col(ip);
                var ioff: i64 = tk_off(ip);
                var ilen: i64 = tk_len(ip);
                cc_expect(1, 102);
                if (cc_peek() == 62) {
                    cc_advance();
                    var iaidx: i64 = cc_parse_expr();
                    cc_expect(63, 102);
                    cc_expect(47, 102);
                    var iarhs: i64 = cc_parse_expr();
                    cc_expect(45, 103);
                    finit = ast_alloc(15, iline, icol, ilen);
                    if (finit >= 0) {
                        ast_set_c0(finit, iaidx);
                        ast_set_c1(finit, iarhs);
                        ast_set_val(finit, cc_pack(ioff, ilen));
                    }
                } else {
                    cc_expect(47, 102);
                    var irhs: i64 = cc_parse_expr();
                    cc_expect(45, 103);
                    finit = ast_alloc(6, iline, icol, ilen);
                    if (finit >= 0) {
                        ast_set_c0(finit, irhs);
                        ast_set_val(finit, cc_pack(ioff, ilen));
                    }
                }
            }
        }
        // Optional condition: defaults to true
        var fcond: i64 = 0 - 1;
        if (cc_peek() == 45) {
            fcond = ast_alloc(21, line, col, 1);
            if (fcond >= 0) { ast_set_val(fcond, 1); }
            cc_advance();
        } else {
            fcond = cc_parse_expr();
            cc_expect(45, 103);
        }
        // Optional step (no trailing semicolon): ident = expr | ident[idx] = expr
        var fstep: i64 = 0 - 1;
        if (cc_peek() != 41) {
            var sp: i64 = g_state[32];
            var sline: i64 = tk_line(sp);
            var scol: i64 = tk_col(sp);
            var soff: i64 = tk_off(sp);
            var slen: i64 = tk_len(sp);
            cc_expect(1, 102);
            if (cc_peek() == 62) {
                cc_advance();
                var saidx: i64 = cc_parse_expr();
                cc_expect(63, 102);
                cc_expect(47, 102);
                var sarhs: i64 = cc_parse_expr();
                fstep = ast_alloc(15, sline, scol, slen);
                if (fstep >= 0) {
                    ast_set_c0(fstep, saidx);
                    ast_set_c1(fstep, sarhs);
                    ast_set_val(fstep, cc_pack(soff, slen));
                }
            } else {
                cc_expect(47, 102);
                var srhs: i64 = cc_parse_expr();
                fstep = ast_alloc(6, sline, scol, slen);
                if (fstep >= 0) {
                    ast_set_c0(fstep, srhs);
                    ast_set_val(fstep, cc_pack(soff, slen));
                }
            }
        }
        cc_expect(41, 102);
        g_state[35] = g_state[35] + 1;
        var fbody: i64 = cc_parse_block();
        g_state[35] = g_state[35] - 1;
        var fwhn: i64 = ast_alloc(8, line, col, 3);
        if (fwhn >= 0) {
            ast_set_c0(fwhn, fcond);
            ast_set_c1(fwhn, fbody);
            ast_set_c2(fwhn, fstep);
        }
        if (finit >= 0) {
            var fblk: i64 = ast_alloc(4, line, col, 3);
            if (fblk >= 0) {
                ast_set_next(finit, fwhn);
                ast_set_c0(fblk, finit);
            }
            return fblk;
        }
        return fwhn;
    }
    if (k == 1) {
        cc_advance();
        var off: i64 = tk_off(p);
        var len: i64 = tk_len(p);
        if (cc_peek() == 40) {
            cc_advance();
            var cargs: i64 = cc_parse_args();
            cc_expect(41, 102);
            cc_expect(45, 103);
            var cs: i64 = ast_alloc(13, line, col, len);
            if (cs >= 0) {
                ast_set_c0(cs, cargs);
                ast_set_val(cs, cc_pack(off, len));
            }
            return cs;
        }
        if (cc_peek() == 62) {
            cc_advance();
            var aidx: i64 = cc_parse_expr();
            cc_expect(63, 102);
            cc_expect(47, 102);
            var arhs: i64 = cc_parse_expr();
            cc_expect(45, 103);
            var ia: i64 = ast_alloc(15, line, col, len);
            if (ia >= 0) {
                ast_set_c0(ia, aidx);
                ast_set_c1(ia, arhs);
                ast_set_val(ia, cc_pack(off, len));
            }
            return ia;
        }
        cc_expect(47, 102);
        var rhs: i64 = cc_parse_expr();
        cc_expect(45, 103);
        var an: i64 = ast_alloc(6, line, col, len);
        if (an >= 0) {
            ast_set_c0(an, rhs);
            ast_set_val(an, cc_pack(off, len));
        }
        return an;
    }

    diag_add_error(102, 1, line, col, tk_len(p));
    cc_advance();
    return 0 - 1;
}

function cc_parse_func(): i64 {
    var kw: i64 = cc_advance();
    var line: i64 = tk_line(kw);
    var col: i64 = tk_col(kw);
    var name_tok: i64 = g_state[32];
    if (!cc_expect(1, 102)) { return 0 - 1; }
    cc_expect(40, 102);

    var phead: i64 = 0 - 1;
    var ptail: i64 = 0 - 1;
    var pcount: i64 = 0;
    while (cc_peek() != 41 && cc_peek() != 0) {
        var ptok: i64 = g_state[32];
        if (!cc_expect(1, 102)) { break; }
        cc_expect(44, 102);
        var pty: i64 = cc_parse_type();
        var pn: i64 = ast_alloc(3, tk_line(ptok), tk_col(ptok), tk_len(ptok));
        if (pn >= 0) {
            ast_set_type(pn, pty);
            ast_set_val(pn, cc_pack(tk_off(ptok), tk_len(ptok)));
            if (phead < 0) { phead = pn; } else { ast_set_next(ptail, pn); }
            ptail = pn;
        }
        pcount = pcount + 1;
        if (cc_peek() == 46) { cc_advance(); continue; }
        break;
    }
    cc_expect(41, 102);
    cc_expect(44, 102);
    var ret_ty: i64 = cc_parse_type();
    var body: i64 = cc_parse_block();

    var fn_node: i64 = ast_alloc(2, line, col, tk_len(name_tok));
    if (fn_node < 0) { return 0 - 1; }
    ast_set_type(fn_node, ret_ty);
    ast_set_c0(fn_node, phead);
    ast_set_c1(fn_node, body);
    ast_set_c2(fn_node, pcount);
    ast_set_val(fn_node, cc_pack(tk_off(name_tok), tk_len(name_tok)));
    return fn_node;
}

// ---- Scope verification passes ----

function cc_resolve_expr(id: i64, func_id: i64): void {
    if (id < 0) { return; }
    var k: i64 = ast_kind(id);
    if (k == 22) {
        var np: i64 = ast_val(id);
        var s: i64 = sym_lookup(cc_lo(np), cc_hi(np), func_id);
        if (s < 0) { diag_add_error(109, 1, ast_line(id), ast_col(id), ast_len(id)); }
        return;
    }
    if (k == 26) {
        var anp: i64 = ast_val(id);
        var as: i64 = sym_lookup(cc_lo(anp), cc_hi(anp), func_id);
        if (as < 0) { diag_add_error(109, 1, ast_line(id), ast_col(id), ast_len(id)); }
        cc_resolve_expr(ast_c0(id), func_id);
        return;
    }
    if (k == 25) {
        var cnp: i64 = ast_val(id);
        var bid: i64 = cc_find_builtin(cc_lo(cnp), cc_hi(cnp));
        if (bid == 0) {
            var cs: i64 = sym_lookup(cc_lo(cnp), cc_hi(cnp), func_id);
            if (cs < 0) { diag_add_error(109, 1, ast_line(id), ast_col(id), ast_len(id)); }
        }
        var arg: i64 = ast_c0(id);
        while (arg >= 0) {
            cc_resolve_expr(arg, func_id);
            arg = ast_next(arg);
        }
        return;
    }
    if (k == 23) {
        cc_resolve_expr(ast_c0(id), func_id);
        return;
    }
    if (k == 24) {
        cc_resolve_expr(ast_c0(id), func_id);
        cc_resolve_expr(ast_c1(id), func_id);
        return;
    }
    if (k == 27) {
        var el: i64 = ast_c0(id);
        while (el >= 0) {
            cc_resolve_expr(el, func_id);
            el = ast_next(el);
        }
        return;
    }
    if (k == 28) {
        cc_resolve_expr(ast_c0(id), func_id);
        return;
    }
    return;
}

function cc_resolve_stmt(id: i64, func_id: i64, depth: i64): void {
    if (id < 0) { return; }
    var k: i64 = ast_kind(id);
    if (k == 4) {
        var s: i64 = ast_c0(id);
        while (s >= 0) {
            cc_resolve_stmt(s, func_id, depth + 1);
            s = ast_next(s);
        }
        return;
    }
    if (k == 5) {
        cc_resolve_expr(ast_c0(id), func_id);
        var np: i64 = ast_val(id);
        var existing: i64 = sym_find_in_scope(cc_lo(np), cc_hi(np), depth, func_id);
        if (existing >= 0) {
            diag_add_error(108, 1, ast_line(id), ast_col(id), ast_len(id));
        } else {
            var sk: i64 = 1;
            var fl: i64 = 0;
            if (ast_c2(id) != 0) { sk = 2; fl = 2; }
            if (ast_c1(id) > 0) { sk = 5; }
            var sid: i64 = sym_add(sk, ast_type(id), depth, func_id, np, cc_pack(ast_c1(id), id));
            sym_set_flags(sid, fl);
        }
        return;
    }
    if (k == 6) {
        var anp: i64 = ast_val(id);
        if (sym_lookup(cc_lo(anp), cc_hi(anp), func_id) < 0) {
            diag_add_error(109, 1, ast_line(id), ast_col(id), ast_len(id));
        }
        cc_resolve_expr(ast_c0(id), func_id);
        return;
    }
    if (k == 15) {
        var inp: i64 = ast_val(id);
        if (sym_lookup(cc_lo(inp), cc_hi(inp), func_id) < 0) {
            diag_add_error(109, 1, ast_line(id), ast_col(id), ast_len(id));
        }
        cc_resolve_expr(ast_c0(id), func_id);
        cc_resolve_expr(ast_c1(id), func_id);
        return;
    }
    if (k == 13) {
        var cnp: i64 = ast_val(id);
        if (cc_find_builtin(cc_lo(cnp), cc_hi(cnp)) == 0 && sym_lookup(cc_lo(cnp), cc_hi(cnp), func_id) < 0) {
            diag_add_error(109, 1, ast_line(id), ast_col(id), ast_len(id));
        }
        var arg: i64 = ast_c0(id);
        while (arg >= 0) {
            cc_resolve_expr(arg, func_id);
            arg = ast_next(arg);
        }
        return;
    }
    if (k == 11 || k == 12) {
        cc_resolve_expr(ast_c0(id), func_id);
        return;
    }
    if (k == 7) {
        cc_resolve_expr(ast_c0(id), func_id);
        cc_resolve_stmt(ast_c1(id), func_id, depth);
        if (ast_c2(id) >= 0) { cc_resolve_stmt(ast_c2(id), func_id, depth); }
        return;
    }
    if (k == 8) {
        cc_resolve_expr(ast_c0(id), func_id);
        cc_resolve_stmt(ast_c1(id), func_id, depth);
        if (ast_c2(id) >= 0) { cc_resolve_stmt(ast_c2(id), func_id, depth); }
        return;
    }
    return;
}

// ---- Stage 1 entry point ----

function code_checker_run(): i64 {
    g_state[32] = 0;
    g_state[35] = 0;
    g_state[36] = 0;

    if (!cc_lex()) {
        g_state[19] = 2;
        return 1;
    }

    var prog: i64 = ast_alloc(1, 1, 1, 0);
    if (prog < 0) { g_state[19] = 2; return 1; }
    g_state[7] = prog;

    var head: i64 = 0 - 1;
    var tail: i64 = 0 - 1;
    while (cc_peek() != 0 && g_state[36] == 0) {
        var item: i64 = 0 - 1;
        if (cc_peek() == 10) {
            item = cc_parse_func();
        } else {
            if (cc_peek() == 11 || cc_peek() == 12) {
                var is_c: i64 = 0;
                if (cc_peek() == 12) { is_c = 1; }
                item = cc_parse_var_decl(is_c);
                if (item >= 0) {
                    if (!ast_set(item * 8 + 0, 14)) { g_state[36] = 1; } // NODE_STATIC_ARRAY
                }
            } else {
                var p: i64 = g_state[32];
                diag_add_error(102, 1, tk_line(p), tk_col(p), tk_len(p));
                cc_advance();
            }
        }
        if (item >= 0) {
            if (head < 0) { head = item; } else { ast_set_next(tail, item); }
            tail = item;
        }
    }
    ast_set_c0(prog, head);

    // Pass 1: register top-level functions & static arrays
    var cur: i64 = head;
    var fid: i64 = 0;
    while (cur >= 0) {
        var ck: i64 = ast_kind(cur);
        var np: i64 = ast_val(cur);
        var noff: i64 = cc_lo(np);
        var nlen: i64 = cc_hi(np);
        if (sym_find_in_scope(noff, nlen, 0, 0 - 1) >= 0) {
            diag_add_error(108, 1, ast_line(cur), ast_col(cur), ast_len(cur));
        } else {
            if (ck == 2) {
                sym_add(4, ast_type(cur), 0, 0 - 1, np, cc_pack(0, cur));
                if (nlen == 4 && cc_kw_match4(noff, 109, 97, 105, 110) && ast_type(cur) == 1) {
                    g_state[10] = fid;
                }
                fid = fid + 1;
            } else {
                if (ck == 14) {
                    var sfl: i64 = 0;
                    if (ast_c2(cur) != 0) { sfl = 2; }
                    var ssid: i64 = sym_add(6, ast_type(cur), 0, 0 - 1, np, cc_pack(ast_c1(cur), cur));
                    sym_set_flags(ssid, sfl);
                    g_state[26] = g_state[26] + 1;
                }
            }
        }
        cur = ast_next(cur);
    }
    g_state[9] = fid;

    if (g_state[10] < 0) {
        diag_add_error(107, 1, 1, 1, 1);
    }

    // Pass 2: resolve params and function bodies
    cur = head;
    fid = 0;
    while (cur >= 0) {
        if (ast_kind(cur) == 2) {
            var par: i64 = ast_c0(cur);
            while (par >= 0) {
                var pnp: i64 = ast_val(par);
                sym_add(3, ast_type(par), 1, fid, pnp, cc_pack(0, par));
                par = ast_next(par);
            }
            cc_resolve_stmt(ast_c1(cur), fid, 1);
            fid = fid + 1;
        }
        cur = ast_next(cur);
    }

    if (g_state[36] != 0) {
        g_state[19] = 2;
        return 1;
    }
    if (diag_has_errors()) {
        g_state[19] = 2;
        return 2;
    }

    g_state[16] = fnv1a_chain_id1();
    g_state[19] = 1;
    return 0;
}
