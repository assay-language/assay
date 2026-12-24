// Assay v0.2 Self-Hosted Compiler — Stage 15: Type Checker & ID2 Chain
// Strict checking for i64 (1), u8 (2), bool (3), void (0), array[T, N], bitwise, const,
// argv/file I/O built-ins, constant folding, and ID2 = FNV-1a(ID1 || "TYPE_v1" || type_buf).

function ty_set(id: i64, ty: i64, is_cvar: i64, is_cexpr: i64, cval: i64): void {
    if (id < 0) { return; }
    var b: i64 = id * 4;
    if (!type_set(b + 3, cval)) { g_state[36] = 1; return; }
    if (!type_set(b + 0, ty)) { g_state[36] = 1; }
    if (!type_set(b + 1, is_cvar)) { g_state[36] = 1; }
    if (!type_set(b + 2, is_cexpr)) { g_state[36] = 1; }
    return;
}

function ty_get(id: i64): i64 {
    if (id < 0) { return 0; }
    return type_get(id * 4 + 0);
}

function ty_is_cexpr(id: i64): i64 {
    if (id < 0) { return 0; }
    return type_get(id * 4 + 2);
}

function ty_cval(id: i64): i64 {
    if (id < 0) { return 0; }
    return type_get(id * 4 + 3);
}

function tc_is_num(t: i64): bool {
    return t == 1 || t == 2;
}

function tc_check_builtin_args(bid: i64, args: i64, line: i64, col: i64, len: i64): i64 {
    var argc: i64 = 0;
    var a0: i64 = 0 - 1;
    var a1: i64 = 0 - 1;
    var cur: i64 = args;
    while (cur >= 0) {
        if (argc == 0) { a0 = cur; }
        if (argc == 1) { a1 = cur; }
        argc = argc + 1;
        cur = ast_next(cur);
    }

    // arg_count() -> i64
    if (bid == 0 - 100) {
        if (argc != 0) { diag_add_error(219, 2, line, col, len); }
        return 1;
    }
    // arg_len(i: i64) -> i64
    if (bid == 0 - 101) {
        if (argc != 1) { diag_add_error(219, 2, line, col, len); return 1; }
        if (tc_check_expr(a0, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        return 1;
    }
    // arg_byte(i: i64, j: i64) -> i64
    if (bid == 0 - 102) {
        if (argc != 2) { diag_add_error(219, 2, line, col, len); return 1; }
        if (tc_check_expr(a0, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        if (tc_check_expr(a1, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a1), ast_col(a1), ast_len(a1)); }
        return 1;
    }
    // file_open_read(idx: i64) -> i64 / file_open_write(idx: i64) -> i64 / file_read(fd: i64) -> i64
    if (bid == 0 - 103 || bid == 0 - 104 || bid == 0 - 105) {
        if (argc != 1) { diag_add_error(219, 2, line, col, len); return 1; }
        if (tc_check_expr(a0, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        return 1;
    }
    // file_write(fd: i64, b: i64) -> i64
    if (bid == 0 - 106) {
        if (argc != 2) { diag_add_error(219, 2, line, col, len); return 1; }
        if (tc_check_expr(a0, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        if (tc_check_expr(a1, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a1), ast_col(a1), ast_len(a1)); }
        return 1;
    }
    // file_close(fd: i64) -> i64
    if (bid == 0 - 107) {
        if (argc != 1) { diag_add_error(219, 2, line, col, len); return 1; }
        if (tc_check_expr(a0, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        return 1;
    }
    // write_byte(b: u8) -> void
    if (bid == 0 - 108) {
        if (argc != 1) { diag_add_error(219, 2, line, col, len); return 0; }
        if (tc_check_expr(a0, 2, g_state[28]) != 2) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        return 0;
    }
    // str_len(s: str) -> i64
    if (bid == 0 - 109) {
        if (argc != 1) { diag_add_error(219, 2, line, col, len); return 1; }
        if (tc_check_expr(a0, 4, g_state[28]) != 4) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        return 1;
    }
    // str_byte(s: str, i: i64) -> u8
    if (bid == 0 - 110) {
        if (argc != 2) { diag_add_error(219, 2, line, col, len); return 2; }
        if (tc_check_expr(a0, 4, g_state[28]) != 4) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        if (tc_check_expr(a1, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a1), ast_col(a1), ast_len(a1)); }
        return 2;
    }
    // file_open_read_str(path: str) -> i64 / file_open_write_str(path: str) -> i64
    if (bid == 0 - 112 || bid == 0 - 113) {
        if (argc != 1) { diag_add_error(219, 2, line, col, len); return 1; }
        if (tc_check_expr(a0, 4, g_state[28]) != 4) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        return 1;
    }
    // mmap(addr: i64, len: i64, prot: i64, flags: i64, fd: i64, off: i64) -> i64
    if (bid == 0 - 114) {
        if (argc != 6) { diag_add_error(219, 2, line, col, len); return 1; }
        var mi: i64 = args;
        while (mi >= 0) {
            if (tc_check_expr(mi, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(mi), ast_col(mi), ast_len(mi)); }
            mi = ast_next(mi);
        }
        return 1;
    }
    // munmap(addr: i64, len: i64) -> i64
    if (bid == 0 - 115) {
        if (argc != 2) { diag_add_error(219, 2, line, col, len); return 1; }
        if (tc_check_expr(a0, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        if (tc_check_expr(a1, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a1), ast_col(a1), ast_len(a1)); }
        return 1;
    }
    // load_u8(addr: i64) -> u8
    if (bid == 0 - 116) {
        if (argc != 1) { diag_add_error(219, 2, line, col, len); return 2; }
        if (tc_check_expr(a0, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        return 2;
    }
    // store_u8(addr: i64, val: u8) -> void
    if (bid == 0 - 117) {
        if (argc != 2) { diag_add_error(219, 2, line, col, len); return 0; }
        if (tc_check_expr(a0, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        if (tc_check_expr(a1, 2, g_state[28]) != 2) { diag_add_error(219, 2, ast_line(a1), ast_col(a1), ast_len(a1)); }
        return 0;
    }
    // load_i64(addr: i64) -> i64
    if (bid == 0 - 118) {
        if (argc != 1) { diag_add_error(219, 2, line, col, len); return 1; }
        if (tc_check_expr(a0, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        return 1;
    }
    // store_i64(addr: i64, val: i64) -> void
    if (bid == 0 - 119) {
        if (argc != 2) { diag_add_error(219, 2, line, col, len); return 0; }
        if (tc_check_expr(a0, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a0), ast_col(a0), ast_len(a0)); }
        if (tc_check_expr(a1, 1, g_state[28]) != 1) { diag_add_error(219, 2, ast_line(a1), ast_col(a1), ast_len(a1)); }
        return 0;
    }
    // syscall(num: i64, a1: i64, a2: i64, a3: i64, a4: i64, a5: i64) -> i64
    if (bid == 0 - 120) {
        if (argc != 6) { diag_add_error(219, 2, line, col, len); return 1; }
        var scur: i64 = args;
        while (scur >= 0) {
            if (tc_check_expr(scur, 1, g_state[28]) != 1) {
                diag_add_error(219, 2, ast_line(scur), ast_col(scur), ast_len(scur));
            }
            scur = ast_next(scur);
        }
        return 1;
    }
    return 0;
}

function tc_check_user_call(sym_id: i64, args: i64, line: i64, col: i64, len: i64): i64 {
    if (sym_id < 0) { return 0; }
    var sb: i64 = sym_id * 8;
    var fn_ast: i64 = cc_hi(sym_get(sb + 7));
    var ret_ty: i64 = sym_get(sb + 1);
    var p: i64 = ast_c0(fn_ast);
    var a: i64 = args;

    while (p >= 0 && a >= 0) {
        var pt: i64 = ast_type(p);
        var at: i64 = tc_check_expr(a, pt, g_state[28]);
        if (at != pt && at >= 0) {
            diag_add_error(207, 2, ast_line(a), ast_col(a), ast_len(a));
        }
        p = ast_next(p);
        a = ast_next(a);
    }
    if (p >= 0 || a >= 0) {
        diag_add_error(206, 2, line, col, len);
    }
    return ret_ty;
}

function tc_fold_bin(op: i64, lv: i64, rv: i64): i64 {
    if (op == 48) { return lv + rv; }
    if (op == 49) { return lv - rv; }
    if (op == 50) { return lv * rv; }
    if (op == 51 && rv != 0) { return lv / rv; }
    if (op == 52 && rv != 0) { return lv % rv; }
    if (op == 64) { return lv & rv; }
    if (op == 65) { return lv | rv; }
    if (op == 66) { return lv ^ rv; }
    if (op == 68) { return lv << rv; }
    if (op == 69) { return lv >> rv; }
    if (op == 53) { if (lv == rv) { return 1; } return 0; }
    if (op == 54) { if (lv != rv) { return 1; } return 0; }
    if (op == 55) { if (lv < rv) { return 1; } return 0; }
    if (op == 56) { if (lv <= rv) { return 1; } return 0; }
    if (op == 57) { if (lv > rv) { return 1; } return 0; }
    if (op == 58) { if (lv >= rv) { return 1; } return 0; }
    if (op == 59) { if (lv != 0 && rv != 0) { return 1; } return 0; }
    if (op == 60) { if (lv != 0 || rv != 0) { return 1; } return 0; }
    return 0;
}

function tc_check_expr(id: i64, expected_ty: i64, func_id: i64): i64 {
    if (id < 0) { return 0; }
    var k: i64 = ast_kind(id);
    var line: i64 = ast_line(id);
    var col: i64 = ast_col(id);
    var len: i64 = ast_len(id);

    // NODE_INT
    if (k == 20) {
        var val: i64 = ast_val(id);
        var res_t: i64 = 1;
        if (expected_ty == 2) {
            if (val < 0 || val > 255) {
                diag_add_error(204, 2, line, col, len);
            }
            res_t = 2;
        }
        ty_set(id, res_t, 0, 1, val);
        return res_t;
    }

    // NODE_BOOL
    if (k == 21) {
        ty_set(id, 3, 0, 1, ast_val(id));
        return 3;
    }

    // NODE_STR_LIT
    if (k == 29) {
        ty_set(id, 4, 0, 0, 0);
        return 4;
    }

    // NODE_IDENT
    if (k == 22) {
        var np: i64 = ast_val(id);
        var sid: i64 = sym_lookup(cc_lo(np), cc_hi(np), func_id);
        if (sid < 0) { return 0; }
        var sb: i64 = sid * 8;
        var sk: i64 = sym_get(sb + 0);
        if (sk == 5 || sk == 6) {
            diag_add_error(217, 2, line, col, len);
        }
        var st: i64 = sym_get(sb + 1);
        var is_c: i64 = 0;
        if ((sym_get(sb + 5) & 2) != 0) { is_c = 1; }
        ty_set(id, st, is_c, 0, 0);
        return st;
    }

    // NODE_INDEX
    if (k == 26) {
        var anp: i64 = ast_val(id);
        var asid: i64 = sym_lookup(cc_lo(anp), cc_hi(anp), func_id);
        if (asid < 0) { return 0; }
        var asb: i64 = asid * 8;
        var ask: i64 = sym_get(asb + 0);
        if (ask != 5 && ask != 6) {
            diag_add_error(217, 2, line, col, len);
        }
        var it: i64 = tc_check_expr(ast_c0(id), 1, func_id);
        if (it != 1) {
            diag_add_error(216, 2, ast_line(ast_c0(id)), ast_col(ast_c0(id)), ast_len(ast_c0(id)));
        }
        var et: i64 = sym_get(asb + 1);
        ty_set(id, et, 0, 0, 0);
        return et;
    }

    // NODE_UNARY
    if (k == 23) {
        var op: i64 = ast_val(id);
        var sub_e: i64 = ast_c0(id);
        var sub_exp: i64 = expected_ty;
        if (op == 61) { sub_exp = 3; }
        var st_u: i64 = tc_check_expr(sub_e, sub_exp, func_id);
        if (op == 61) {
            if (st_u != 3) { diag_add_error(202, 2, line, col, len); }
            var ucv: i64 = 0;
            if (ty_cval(sub_e) == 0) { ucv = 1; }
            ty_set(id, 3, 0, ty_is_cexpr(sub_e), ucv);
            return 3;
        }
        if (!tc_is_num(st_u)) {
            diag_add_error(202, 2, line, col, len);
            ty_set(id, 1, 0, 0, 0);
            return 1;
        }
        if (op == 49 && expected_ty == 2 && ty_is_cexpr(sub_e) == 1 && ty_cval(sub_e) > 0) {
            diag_add_error(204, 2, line, col, len);
        }
        var rcv: i64 = 0;
        if (ty_is_cexpr(sub_e) == 1) {
            if (op == 49) { rcv = 0 - ty_cval(sub_e); }
            if (op == 67) { rcv = ~ty_cval(sub_e); }
        }
        ty_set(id, st_u, 0, ty_is_cexpr(sub_e), rcv);
        return st_u;
    }

    // NODE_BINARY
    if (k == 24) {
        var bop: i64 = ast_val(id);
        var lhs: i64 = ast_c0(id);
        var rhs: i64 = ast_c1(id);
        var lt: i64 = tc_check_expr(lhs, 0, func_id);
        var rt: i64 = tc_check_expr(rhs, lt, func_id);
        var both_c: i64 = 0;
        if (ty_is_cexpr(lhs) == 1 && ty_is_cexpr(rhs) == 1) { both_c = 1; }
        var cv: i64 = 0;
        if (both_c == 1) { cv = tc_fold_bin(bop, ty_cval(lhs), ty_cval(rhs)); }

        // Logical && ||
        if (bop == 59 || bop == 60) {
            if (lt != 3 || rt != 3) { diag_add_error(202, 2, line, col, len); }
            ty_set(id, 3, 0, both_c, cv);
            return 3;
        }
        // Equality == !=
        if (bop == 53 || bop == 54) {
            if (lt != rt || lt == 4) { diag_add_error(202, 2, line, col, len); }
            ty_set(id, 3, 0, both_c, cv);
            return 3;
        }
        // Relational < <= > >=
        if (bop >= 55 && bop <= 58) {
            if (lt != rt || !tc_is_num(lt)) { diag_add_error(202, 2, line, col, len); }
            ty_set(id, 3, 0, both_c, cv);
            return 3;
        }
        // Arithmetic & bitwise
        if (lt != rt || !tc_is_num(lt)) {
            diag_add_error(202, 2, line, col, len);
        }
        ty_set(id, lt, 0, both_c, cv);
        return lt;
    }

    // NODE_CALL
    if (k == 25) {
        var cnp: i64 = ast_val(id);
        var bid: i64 = cc_find_builtin(cc_lo(cnp), cc_hi(cnp));
        var ct: i64 = 0;
        if (bid != 0) {
            ct = tc_check_builtin_args(bid, ast_c0(id), line, col, len);
        } else {
            var csid: i64 = sym_lookup(cc_lo(cnp), cc_hi(cnp), func_id);
            ct = tc_check_user_call(csid, ast_c0(id), line, col, len);
        }
        if (ct == 0) {
            diag_add_error(211, 2, line, col, len);
        }
        ty_set(id, ct, 0, 0, 0);
        return ct;
    }

    // NODE_ARRAY_INIT / NODE_ARRAY_FILL checked inside var decl
    ty_set(id, expected_ty, 0, 0, 0);
    return expected_ty;
}

function tc_check_array_init(init_e: i64, elem_ty: i64, decl_len: i64, func_id: i64): void {
    if (init_e < 0) { return; }
    var ik: i64 = ast_kind(init_e);
    if (ik == 27) {
        if (ast_val(init_e) != decl_len) {
            diag_add_error(214, 2, ast_line(init_e), ast_col(init_e), ast_len(init_e));
        }
        var el: i64 = ast_c0(init_e);
        while (el >= 0) {
            var elt: i64 = tc_check_expr(el, elem_ty, func_id);
            if (elt != elem_ty) {
                diag_add_error(215, 2, ast_line(el), ast_col(el), ast_len(el));
            }
            el = ast_next(el);
        }
        ty_set(init_e, elem_ty, 0, 0, 0);
        return;
    }
    if (ik == 28) {
        if (ast_val(init_e) != decl_len) {
            diag_add_error(214, 2, ast_line(init_e), ast_col(init_e), ast_len(init_e));
        }
        var ft: i64 = tc_check_expr(ast_c0(init_e), elem_ty, func_id);
        if (ft != elem_ty) {
            diag_add_error(215, 2, ast_line(init_e), ast_col(init_e), ast_len(init_e));
        }
        ty_set(init_e, elem_ty, 0, 0, 0);
        return;
    }
    diag_add_error(213, 2, ast_line(init_e), ast_col(init_e), ast_len(init_e));
    return;
}

function tc_check_stmt(id: i64, func_id: i64, ret_ty: i64): void {
    if (id < 0) { return; }
    var k: i64 = ast_kind(id);
    var line: i64 = ast_line(id);
    var col: i64 = ast_col(id);
    var len: i64 = ast_len(id);

    if (k == 4) {
        var s: i64 = ast_c0(id);
        while (s >= 0) {
            tc_check_stmt(s, func_id, ret_ty);
            s = ast_next(s);
        }
        return;
    }
    if (k == 5) {
        var vty: i64 = ast_type(id);
        if (vty == 0) { diag_add_error(205, 2, line, col, len); }
        var alen: i64 = ast_c1(id);
        if (alen > 0) {
            tc_check_array_init(ast_c0(id), vty, alen, func_id);
        } else {
            var it: i64 = tc_check_expr(ast_c0(id), vty, func_id);
            if (it != vty) {
                diag_add_error(210, 2, line, col, len);
            }
        }
        ty_set(id, vty, ast_c2(id), 0, 0);
        return;
    }
    if (k == 6) {
        var anp: i64 = ast_val(id);
        var sid: i64 = sym_lookup(cc_lo(anp), cc_hi(anp), func_id);
        if (sid >= 0) {
            var sb: i64 = sid * 8;
            if ((sym_get(sb + 5) & 2) != 0) { diag_add_error(203, 2, line, col, len); }
            if (sym_get(sb + 0) == 5 || sym_get(sb + 0) == 6) { diag_add_error(217, 2, line, col, len); }
            var lt: i64 = sym_get(sb + 1);
            var rt: i64 = tc_check_expr(ast_c0(id), lt, func_id);
            if (rt != lt) { diag_add_error(210, 2, line, col, len); }
        }
        return;
    }
    if (k == 15) {
        var inp: i64 = ast_val(id);
        var isid: i64 = sym_lookup(cc_lo(inp), cc_hi(inp), func_id);
        if (isid >= 0) {
            var isb: i64 = isid * 8;
            if (sym_get(isb + 0) != 5 && sym_get(isb + 0) != 6) { diag_add_error(217, 2, line, col, len); }
            if ((sym_get(isb + 5) & 2) != 0) { diag_add_error(218, 2, line, col, len); }
            if (tc_check_expr(ast_c0(id), 1, func_id) != 1) {
                diag_add_error(216, 2, ast_line(ast_c0(id)), ast_col(ast_c0(id)), ast_len(ast_c0(id)));
            }
            var elem_t: i64 = sym_get(isb + 1);
            if (tc_check_expr(ast_c1(id), elem_t, func_id) != elem_t) {
                diag_add_error(210, 2, line, col, len);
            }
        }
        return;
    }
    if (k == 7) {
        if (tc_check_expr(ast_c0(id), 3, func_id) != 3) {
            diag_add_error(201, 2, ast_line(ast_c0(id)), ast_col(ast_c0(id)), ast_len(ast_c0(id)));
        }
        tc_check_stmt(ast_c1(id), func_id, ret_ty);
        if (ast_c2(id) >= 0) { tc_check_stmt(ast_c2(id), func_id, ret_ty); }
        return;
    }
    if (k == 8) {
        if (tc_check_expr(ast_c0(id), 3, func_id) != 3) {
            diag_add_error(201, 2, ast_line(ast_c0(id)), ast_col(ast_c0(id)), ast_len(ast_c0(id)));
        }
        tc_check_stmt(ast_c1(id), func_id, ret_ty);
        if (ast_c2(id) >= 0) { tc_check_stmt(ast_c2(id), func_id, ret_ty); }
        return;
    }
    if (k == 11) {
        var re: i64 = ast_c0(id);
        if (ret_ty == 0) {
            if (re >= 0) { diag_add_error(212, 2, line, col, len); }
            return;
        }
        if (re < 0) {
            diag_add_error(212, 2, line, col, len);
            return;
        }
        if (tc_check_expr(re, ret_ty, func_id) != ret_ty) {
            diag_add_error(208, 2, ast_line(re), ast_col(re), ast_len(re));
        }
        return;
    }
    if (k == 12) {
        var we: i64 = ast_c0(id);
        if (tc_check_expr(we, 1, func_id) != 1) {
            diag_add_error(209, 2, ast_line(we), ast_col(we), ast_len(we));
        }
        return;
    }
    if (k == 13) {
        var cnp: i64 = ast_val(id);
        var bid: i64 = cc_find_builtin(cc_lo(cnp), cc_hi(cnp));
        if (bid != 0) {
            tc_check_builtin_args(bid, ast_c0(id), line, col, len);
        } else {
            var csid: i64 = sym_lookup(cc_lo(cnp), cc_hi(cnp), func_id);
            tc_check_user_call(csid, ast_c0(id), line, col, len);
        }
        return;
    }
    return;
}

function type_checker_run(): i64 {
    if (g_state[19] != 1) {
        g_state[20] = 0;
        return 3;
    }

    var acnt: i64 = g_state[6] * 4;
    var i: i64 = 0;
    while (i < acnt) {
        if (!type_set(i, 0)) { g_state[36] = 1; }
        i = i + 1;
    }

    var prog: i64 = g_state[7];
    var cur: i64 = ast_c0(prog);
    var fid: i64 = 0;

    while (cur >= 0) {
        var ck: i64 = ast_kind(cur);
        if (ck == 14) {
            // Static array
            var sty: i64 = ast_type(cur);
            if (sty == 0) { diag_add_error(205, 2, ast_line(cur), ast_col(cur), ast_len(cur)); }
            tc_check_array_init(ast_c0(cur), sty, ast_c1(cur), 0 - 1);
            ty_set(cur, sty, ast_c2(cur), 0, 0);
        }
        if (ck == 2) {
            g_state[28] = fid;
            var rty: i64 = ast_type(cur);
            var p: i64 = ast_c0(cur);
            while (p >= 0) {
                if (ast_type(p) == 0) {
                    diag_add_error(205, 2, ast_line(p), ast_col(p), ast_len(p));
                }
                ty_set(p, ast_type(p), 0, 0, 0);
                p = ast_next(p);
            }
            tc_check_stmt(ast_c1(cur), fid, rty);
            ty_set(cur, rty, 0, 0, 0);
            fid = fid + 1;
        }
        cur = ast_next(cur);
    }

    if (diag_has_errors()) {
        g_state[20] = 2;
        return 3;
    }

    g_state[17] = fnv1a_chain_id2(g_state[16]);
    g_state[20] = 1;
    return 0;
}
