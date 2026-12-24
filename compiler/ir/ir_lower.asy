// Assay v0.2 Self-Hosted Compiler — Stage 16: Flat 32-byte IR Lowering & --dump-ir
// Reads ast_buf, sym_buf, type_buf (never mutates AST or type_buf).
// Writes func_buf, ir_buf, g_state[11] (ir_count), g_state[21] (stage3_status).
//
// IROp packed layout (4 i64 at i*4):
//   0 cc_pack(op, ty)   1 cc_pack(dst, src1)   2 cc_pack(src2, line)   3 imm
//
// FuncEntry layout (8 i64 at fid*8):
//   0 sym_id   1 ret_ty   2 param_cnt   3 frame_slots   4 frame_bytes   5 ir_start   6 ir_count   7 label_count

var ir_brk_lbl: array[i64, 32] = [0; 32];
var ir_cnt_lbl: array[i64, 32] = [0; 32];

function ir_new_slot(): i64 {
    var s: i64 = g_state[30];
    g_state[30] = s + 1;
    return s;
}

function ir_new_label(): i64 {
    var l: i64 = g_state[31];
    g_state[31] = l + 1;
    return l;
}

function ir_emit(op: i64, ty: i64, dst: i64, src1: i64, src2: i64, imm: i64): i64 {
    var idx: i64 = g_state[11];
    var b: i64 = idx * 4;
    if (!ir_set(b + 0, cc_pack(op, ty))) { g_state[36] = 1; diag_add_error(3, 0, 1, 1, 0); return 0 - 1; }
    ir_set(b + 1, cc_pack(dst, src1));
    ir_set(b + 2, cc_pack(src2, 0));
    ir_set(b + 3, imm);
    g_state[11] = idx + 1;
    return idx;
}

function ir_op(i: i64): i64 { return cc_lo(ir_get(i * 4 + 0)); }
function ir_ty(i: i64): i64 { return cc_hi(ir_get(i * 4 + 0)); }
function ir_dst(i: i64): i64 { return cc_lo(ir_get(i * 4 + 1)); }
function ir_src1(i: i64): i64 { return cc_hi(ir_get(i * 4 + 1)); }
function ir_src2(i: i64): i64 { return cc_lo(ir_get(i * 4 + 2)); }
function ir_imm(i: i64): i64 { return ir_get(i * 4 + 3); }

function ir_bin_opcode(tok_op: i64): i64 {
    if (tok_op == 48) { return 6; }  // OP_ADD
    if (tok_op == 49) { return 7; }  // OP_SUB
    if (tok_op == 50) { return 8; }  // OP_MUL
    if (tok_op == 51) { return 9; }  // OP_DIV
    if (tok_op == 52) { return 10; } // OP_MOD
    if (tok_op == 53) { return 12; } // OP_EQ
    if (tok_op == 54) { return 13; } // OP_NE
    if (tok_op == 55) { return 14; } // OP_LT
    if (tok_op == 56) { return 15; } // OP_LE
    if (tok_op == 57) { return 16; } // OP_GT
    if (tok_op == 58) { return 17; } // OP_GE
    if (tok_op == 64) { return 25; } // OP_BAND
    if (tok_op == 65) { return 26; } // OP_BOR
    if (tok_op == 66) { return 27; } // OP_BXOR
    if (tok_op == 68) { return 29; } // OP_SHL
    if (tok_op == 69) { return 30; } // OP_SHR
    return 6;
}

function ir_lower_call(id: i64, func_id: i64, want_dst: bool): i64 {
    var cnp: i64 = ast_val(id);
    var bid: i64 = cc_find_builtin(cc_lo(cnp), cc_hi(cnp));
    var rty: i64 = ty_get(id);
    var args: i64 = ast_c0(id);

    // Emit OP_ARG for each argument
    var a: i64 = args;
    var ai: i64 = 0;
    while (a >= 0) {
        var aslot: i64 = ir_lower_expr(a, func_id);
        ir_emit(21, ty_get(a), ai, aslot, 0 - 1, 0);
        ai = ai + 1;
        a = ast_next(a);
    }

    var dst: i64 = 0 - 1;
    if (want_dst && rty != 0) {
        dst = ir_new_slot();
    }

    if (bid != 0) {
        var bop: i64 = 36 + (0 - 100 - bid); // -100->36 .. -108->44
        ir_emit(bop, rty, dst, ai, 0 - 1, 0);
        return dst;
    }

    var csid: i64 = sym_lookup(cc_lo(cnp), cc_hi(cnp), func_id);
    var callee_fid: i64 = 0;
    if (csid >= 0) {
        var fi: i64 = 0;
        var fcnt: i64 = g_state[9];
        while (fi < fcnt) {
            if (func_get(fi * 8 + 0) == csid) { callee_fid = fi; break; }
            fi = fi + 1;
        }
    }
    ir_emit(22, rty, dst, callee_fid, ai, 0);
    return dst;
}

function ir_lower_expr(id: i64, func_id: i64): i64 {
    if (id < 0) { return 0 - 1; }
    var k: i64 = ast_kind(id);
    var ty: i64 = ty_get(id);

    // NODE_INT / NODE_BOOL
    if (k == 20 || k == 21) {
        var cslot: i64 = ir_new_slot();
        ir_emit(4, ty, cslot, 0 - 1, 0 - 1, ast_val(id));
        return cslot;
    }

    // NODE_STR_LIT
    if (k == 29) {
        var snp: i64 = ast_val(id);
        var str_id: i64 = g_state[40];
        g_state[40] = str_id + 1;
        var sslot: i64 = ir_new_slot();
        ir_emit(47, 4, sslot, cc_lo(snp), cc_hi(snp), str_id);
        return sslot;
    }

    // NODE_IDENT
    if (k == 22) {
        var np: i64 = ast_val(id);
        var sid: i64 = sym_lookup(cc_lo(np), cc_hi(np), func_id);
        if (sid < 0) { return 0 - 1; }
        if (!sym_set(sid * 8 + 5, sym_get(sid * 8 + 5) | 1)) { g_state[36] = 1; } // mark read
        return sym_get(sid * 8 + 2);
    }

    // NODE_INDEX
    if (k == 26) {
        var anp: i64 = ast_val(id);
        var asid: i64 = sym_lookup(cc_lo(anp), cc_hi(anp), func_id);
        if (asid < 0) { return 0 - 1; }
        if (!sym_set(asid * 8 + 5, sym_get(asid * 8 + 5) | 1)) { g_state[36] = 1; }
        var idx_slot: i64 = ir_lower_expr(ast_c0(id), func_id);
        var res_slot: i64 = ir_new_slot();
        var alen: i64 = cc_lo(sym_get(asid * 8 + 7));
        var base: i64 = sym_get(asid * 8 + 2);
        if (sym_get(asid * 8 + 0) == 6) {
            ir_emit(34, ty, res_slot, idx_slot, base, alen); // OP_SARR_LOAD
        } else {
            ir_emit(32, ty, res_slot, idx_slot, base, alen); // OP_ARR_LOAD
        }
        return res_slot;
    }

    // NODE_UNARY
    if (k == 23) {
        var op: i64 = ast_val(id);
        var sub_slot: i64 = ir_lower_expr(ast_c0(id), func_id);
        var udst: i64 = ir_new_slot();
        var uop: i64 = 11; // OP_NEG
        if (op == 61) { uop = 18; } // OP_NOT
        if (op == 67) { uop = 28; } // OP_BNOT
        ir_emit(uop, ty, udst, sub_slot, 0 - 1, 0);
        return udst;
    }

    // NODE_BINARY
    if (k == 24) {
        var bop: i64 = ast_val(id);

        // Short-circuit &&
        if (bop == 59) {
            var dst_and: i64 = ir_new_slot();
            var lbl_false: i64 = ir_new_label();
            var lbl_end: i64 = ir_new_label();
            var ls: i64 = ir_lower_expr(ast_c0(id), func_id);
            ir_emit(20, 3, lbl_false, ls, 0 - 1, 0);
            var rs: i64 = ir_lower_expr(ast_c1(id), func_id);
            ir_emit(5, 3, dst_and, rs, 0 - 1, 0);
            ir_emit(19, 0, lbl_end, 0 - 1, 0 - 1, 0);
            ir_emit(3, 0, lbl_false, 0 - 1, 0 - 1, 0);
            ir_emit(4, 3, dst_and, 0 - 1, 0 - 1, 0);
            ir_emit(3, 0, lbl_end, 0 - 1, 0 - 1, 0);
            return dst_and;
        }

        // Short-circuit ||
        if (bop == 60) {
            var dst_or: i64 = ir_new_slot();
            var lbl_rhs: i64 = ir_new_label();
            var lbl_oend: i64 = ir_new_label();
            var ols: i64 = ir_lower_expr(ast_c0(id), func_id);
            ir_emit(20, 3, lbl_rhs, ols, 0 - 1, 0);
            ir_emit(4, 3, dst_or, 0 - 1, 0 - 1, 1);
            ir_emit(19, 0, lbl_oend, 0 - 1, 0 - 1, 0);
            ir_emit(3, 0, lbl_rhs, 0 - 1, 0 - 1, 0);
            var ors: i64 = ir_lower_expr(ast_c1(id), func_id);
            ir_emit(5, 3, dst_or, ors, 0 - 1, 0);
            ir_emit(3, 0, lbl_oend, 0 - 1, 0 - 1, 0);
            return dst_or;
        }

        var lslot: i64 = ir_lower_expr(ast_c0(id), func_id);
        var rslot: i64 = ir_lower_expr(ast_c1(id), func_id);
        var bdst: i64 = ir_new_slot();
        ir_emit(ir_bin_opcode(bop), ty, bdst, lslot, rslot, 0);
        return bdst;
    }

    // NODE_CALL
    if (k == 25) {
        return ir_lower_call(id, func_id, true);
    }

    return 0 - 1;
}

function ir_lower_stmt(id: i64, func_id: i64): void {
    if (id < 0) { return; }
    var k: i64 = ast_kind(id);

    if (k == 4) {
        var s: i64 = ast_c0(id);
        while (s >= 0) {
            ir_lower_stmt(s, func_id);
            s = ast_next(s);
        }
        return;
    }

    if (k == 5) {
        var np: i64 = ast_val(id);
        var sid: i64 = sym_lookup(cc_lo(np), cc_hi(np), func_id);
        var ty: i64 = ast_type(id);
        var alen: i64 = ast_c1(id);
        if (alen > 0) {
            var base: i64 = g_state[30];
            g_state[30] = base + alen;
            if (sid >= 0) { if (!sym_set(sid * 8 + 2, base)) { g_state[36] = 1; } }
            var init_e: i64 = ast_c0(id);
            if (init_e >= 0 && ast_kind(init_e) == 27) {
                var el: i64 = ast_c0(init_e);
                var ei: i64 = 0;
                while (el >= 0) {
                    var islot: i64 = ir_new_slot();
                    ir_emit(4, 1, islot, 0 - 1, 0 - 1, ei);
                    var vslot: i64 = ir_lower_expr(el, func_id);
                    ir_emit(31, ty, base, islot, vslot, alen);
                    ei = ei + 1;
                    el = ast_next(el);
                }
            }
            if (init_e >= 0 && ast_kind(init_e) == 28) {
                var fval: i64 = ir_lower_expr(ast_c0(init_e), func_id);
                var fi: i64 = 0;
                while (fi < alen) {
                    var fislot: i64 = ir_new_slot();
                    ir_emit(4, 1, fislot, 0 - 1, 0 - 1, fi);
                    ir_emit(31, ty, base, fislot, fval, alen);
                    fi = fi + 1;
                }
            }
            return;
        }
        var vslot2: i64 = ir_new_slot();
        if (sid >= 0) { if (!sym_set(sid * 8 + 2, vslot2)) { g_state[36] = 1; } }
        var rhs: i64 = ir_lower_expr(ast_c0(id), func_id);
        ir_emit(5, ty, vslot2, rhs, 0 - 1, 0);
        return;
    }

    if (k == 6) {
        var anp: i64 = ast_val(id);
        var asid: i64 = sym_lookup(cc_lo(anp), cc_hi(anp), func_id);
        var arhs: i64 = ir_lower_expr(ast_c0(id), func_id);
        if (asid >= 0) {
            ir_emit(5, sym_get(asid * 8 + 1), sym_get(asid * 8 + 2), arhs, 0 - 1, 0);
        }
        return;
    }

    if (k == 15) {
        var inp: i64 = ast_val(id);
        var isid: i64 = sym_lookup(cc_lo(inp), cc_hi(inp), func_id);
        var idx_s: i64 = ir_lower_expr(ast_c0(id), func_id);
        var val_s: i64 = ir_lower_expr(ast_c1(id), func_id);
        if (isid >= 0) {
            var ilen: i64 = cc_lo(sym_get(isid * 8 + 7));
            var ibase: i64 = sym_get(isid * 8 + 2);
            var ity: i64 = sym_get(isid * 8 + 1);
            if (sym_get(isid * 8 + 0) == 6) {
                ir_emit(35, ity, ibase, idx_s, val_s, ilen); // OP_SARR_STORE
            } else {
                ir_emit(33, ity, ibase, idx_s, val_s, ilen); // OP_ARR_STORE
            }
        }
        return;
    }

    if (k == 7) {
        var cslot: i64 = ir_lower_expr(ast_c0(id), func_id);
        var else_b: i64 = ast_c2(id);
        if (else_b < 0) {
            var l_end: i64 = ir_new_label();
            ir_emit(20, 3, l_end, cslot, 0 - 1, 0);
            ir_lower_stmt(ast_c1(id), func_id);
            ir_emit(3, 0, l_end, 0 - 1, 0 - 1, 0);
            return;
        }
        var l_else: i64 = ir_new_label();
        var l_done: i64 = ir_new_label();
        ir_emit(20, 3, l_else, cslot, 0 - 1, 0);
        ir_lower_stmt(ast_c1(id), func_id);
        ir_emit(19, 0, l_done, 0 - 1, 0 - 1, 0);
        ir_emit(3, 0, l_else, 0 - 1, 0 - 1, 0);
        ir_lower_stmt(else_b, func_id);
        ir_emit(3, 0, l_done, 0 - 1, 0 - 1, 0);
        return;
    }

    if (k == 8) {
        var step_s: i64 = ast_c2(id);
        var l_top: i64 = ir_new_label();
        var l_cnt: i64 = l_top;
        if (step_s >= 0) { l_cnt = ir_new_label(); }
        var l_brk: i64 = ir_new_label();
        var dp: i64 = g_state[35];
        if (dp < 32) {
            ir_cnt_lbl[dp] = l_cnt;
            ir_brk_lbl[dp] = l_brk;
            g_state[35] = dp + 1;
        }
        ir_emit(3, 0, l_top, 0 - 1, 0 - 1, 0);
        var wc: i64 = ir_lower_expr(ast_c0(id), func_id);
        ir_emit(20, 3, l_brk, wc, 0 - 1, 0);
        ir_lower_stmt(ast_c1(id), func_id);
        if (step_s >= 0) {
            ir_emit(3, 0, l_cnt, 0 - 1, 0 - 1, 0);
            ir_lower_stmt(step_s, func_id);
        }
        ir_emit(19, 0, l_top, 0 - 1, 0 - 1, 0);
        ir_emit(3, 0, l_brk, 0 - 1, 0 - 1, 0);
        if (dp < 32) { g_state[35] = dp; }
        return;
    }

    if (k == 9) {
        if (g_state[35] > 0) {
            ir_emit(19, 0, ir_brk_lbl[g_state[35] - 1], 0 - 1, 0 - 1, 0);
        }
        return;
    }

    if (k == 10) {
        if (g_state[35] > 0) {
            ir_emit(19, 0, ir_cnt_lbl[g_state[35] - 1], 0 - 1, 0 - 1, 0);
        }
        return;
    }

    if (k == 11) {
        var re: i64 = ast_c0(id);
        if (re < 0) {
            ir_emit(23, 0, 0 - 1, 0 - 1, 0 - 1, 0);
        } else {
            var rslot: i64 = ir_lower_expr(re, func_id);
            ir_emit(23, ty_get(re), 0 - 1, rslot, 0 - 1, 0);
        }
        return;
    }

    if (k == 12) {
        var wslot: i64 = ir_lower_expr(ast_c0(id), func_id);
        ir_emit(24, 1, 0 - 1, wslot, 0 - 1, 0);
        return;
    }

    if (k == 13) {
        ir_lower_call(id, func_id, false);
        return;
    }
    return;
}

function ir_lower_run(): i64 {
    if (g_state[20] != 1) {
        g_state[21] = 0;
        return 1;
    }

    g_state[11] = 0;
    g_state[36] = 0;
    g_state[40] = 0;

    var cur: i64 = ast_c0(g_state[7]);
    var fid: i64 = 0;
    var sarr_id: i64 = 0;

    // Assign static array IDs first
    while (cur >= 0) {
        if (ast_kind(cur) == 14) {
            var snp: i64 = ast_val(cur);
            var ssid: i64 = sym_lookup(cc_lo(snp), cc_hi(snp), 0 - 1);
            if (ssid >= 0) { if (!sym_set(ssid * 8 + 2, sarr_id)) { g_state[36] = 1; } }
            sarr_id = sarr_id + 1;
        }
        cur = ast_next(cur);
    }

    // Record function sym IDs in func table before lowering calls
    cur = ast_c0(g_state[7]);
    fid = 0;
    while (cur >= 0) {
        if (ast_kind(cur) == 2) {
            var fnp: i64 = ast_val(cur);
            var fsid: i64 = sym_lookup(cc_lo(fnp), cc_hi(fnp), 0 - 1);
            if (!func_set(fid * 8 + 0, fsid)) { g_state[36] = 1; }
            if (!func_set(fid * 8 + 1, ast_type(cur))) { g_state[36] = 1; }
            fid = fid + 1;
        }
        cur = ast_next(cur);
    }

    // Lower each function body
    cur = ast_c0(g_state[7]);
    fid = 0;
    while (cur >= 0) {
        if (ast_kind(cur) == 2) {
            g_state[28] = fid;
            g_state[30] = 0;
            g_state[31] = 0;
            g_state[35] = 0;

            var ir_start: i64 = g_state[11];
            var begin_idx: i64 = ir_emit(1, ast_type(cur), fid, 0, 0, 0);

            var par: i64 = ast_c0(cur);
            var pcnt: i64 = 0;
            while (par >= 0) {
                var pnp: i64 = ast_val(par);
                var psid: i64 = sym_lookup(cc_lo(pnp), cc_hi(pnp), fid);
                var pslot: i64 = ir_new_slot();
                if (psid >= 0) { if (!sym_set(psid * 8 + 2, pslot)) { g_state[36] = 1; } }
                pcnt = pcnt + 1;
                par = ast_next(par);
            }

            // Emit static array initializers at entry to main
            if (fid == g_state[10]) {
                var sd: i64 = ast_c0(g_state[7]);
                while (sd >= 0) {
                    if (ast_kind(sd) == 14) {
                        var sdnp: i64 = ast_val(sd);
                        var sdsid: i64 = sym_lookup(cc_lo(sdnp), cc_hi(sdnp), 0 - 1);
                        if (sdsid >= 0) {
                            var sdbase: i64 = sym_get(sdsid * 8 + 2);
                            var sdty: i64 = sym_get(sdsid * 8 + 1);
                            var sdlen: i64 = cc_lo(sym_get(sdsid * 8 + 7));
                            var sdinit: i64 = ast_c0(sd);
                            if (sdinit >= 0 && ast_kind(sdinit) == 27) {
                                var sdel: i64 = ast_c0(sdinit);
                                var sdei: i64 = 0;
                                while (sdel >= 0) {
                                    var sdislot: i64 = ir_new_slot();
                                    ir_emit(4, 1, sdislot, 0 - 1, 0 - 1, sdei);
                                    var sdvslot: i64 = ir_lower_expr(sdel, fid);
                                    ir_emit(35, sdty, sdbase, sdislot, sdvslot, sdlen);
                                    sdei = sdei + 1;
                                    sdel = ast_next(sdel);
                                }
                            }
                            if (sdinit >= 0 && ast_kind(sdinit) == 28) {
                                var sdfexpr: i64 = ast_c0(sdinit);
                                if (!(ast_kind(sdfexpr) == 20 && ast_val(sdfexpr) == 0)) {
                                    var sdfval: i64 = ir_lower_expr(sdfexpr, fid);
                                    var sdfi: i64 = 0;
                                    while (sdfi < sdlen) {
                                        var sdfislot: i64 = ir_new_slot();
                                        ir_emit(4, 1, sdfislot, 0 - 1, 0 - 1, sdfi);
                                        ir_emit(35, sdty, sdbase, sdfislot, sdfval, sdlen);
                                        sdfi = sdfi + 1;
                                    }
                                }
                            }
                        }
                    }
                    sd = ast_next(sd);
                }
            }

            ir_lower_stmt(ast_c1(cur), fid);
            ir_emit(2, ast_type(cur), fid, 0 - 1, 0 - 1, 0);

            var fslots: i64 = g_state[30];
            var fbytes: i64 = ((fslots * 8) + 15) & (0 - 16);
            if (begin_idx >= 0) {
                if (!ir_set(begin_idx * 4 + 1, cc_pack(fid, fslots))) { g_state[36] = 1; }
                if (!ir_set(begin_idx * 4 + 2, cc_pack(fbytes, 0))) { g_state[36] = 1; }
            }

            var fb: i64 = fid * 8;
            if (!func_set(fb + 2, pcnt)) { g_state[36] = 1; }
            if (!func_set(fb + 3, fslots)) { g_state[36] = 1; }
            if (!func_set(fb + 4, fbytes)) { g_state[36] = 1; }
            if (!func_set(fb + 5, ir_start)) { g_state[36] = 1; }
            if (!func_set(fb + 6, g_state[11] - ir_start)) { g_state[36] = 1; }
            if (!func_set(fb + 7, g_state[31])) { g_state[36] = 1; }

            fid = fid + 1;
        }
        cur = ast_next(cur);
    }

    if (g_state[36] != 0) {
        g_state[21] = 2;
        return 1;
    }

    g_state[21] = 1;
    return 0;
}

function ir_dump(): void {
    var cnt: i64 = g_state[11];
    var i: i64 = 0;
    while (i < cnt) {
        io_put_u64(i);
        write_byte(58); write_byte(32);
        write_byte(111); write_byte(112); write_byte(61);
        io_put_u64(ir_op(i));
        write_byte(32);
        write_byte(116); write_byte(61);
        io_put_u64(ir_ty(i));
        write_byte(32);
        write_byte(100); write_byte(61);
        io_put_i64(ir_dst(i));
        write_byte(32);
        write_byte(115); write_byte(49); write_byte(61);
        io_put_i64(ir_src1(i));
        write_byte(32);
        write_byte(115); write_byte(50); write_byte(61);
        io_put_i64(ir_src2(i));
        write_byte(32);
        write_byte(105); write_byte(61);
        io_put_i64(ir_imm(i));
        io_put_nl();
        i = i + 1;
    }
    return;
}
