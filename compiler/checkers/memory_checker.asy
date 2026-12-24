// Assay v0.2 Self-Hosted Compiler — Stage 17a: Memory Checker, Floyd-Warshall & ID3
// Reads ast_buf, sym_buf, type_buf, func_buf, ir_buf.
// Writes mem_report_buf, call_matrix, g_state[18] (ID3), g_state[22] (stage4_status).

// Per-function const trackers are allocated dynamically via mmap (no slot cap).

function mc_type_bytes(t: i64): i64 {
    if (t == 2) { return 1; } // u8
    if (t == 0) { return 0; } // void
    return 8;                 // i64 / bool
}

function memory_checker_run(): i64 {
    if (g_state[21] != 1) {
        g_state[22] = 0;
        return 4;
    }

    var fcnt: i64 = g_state[9];
    var cmat_bytes: i64 = fcnt * fcnt;
    var cmat_ptr: i64 = 0;
    if (cmat_bytes > 0) {
        cmat_ptr = mmap(0, cmat_bytes, 3, 34, 0 - 1, 0);
        if (cmat_ptr < 0) {
            g_state[22] = 2;
            return 4;
        }
    }
    var i: i64 = 0;
    while (i < fcnt * 8) {
        if (!mrep_set(i, 0)) {
            if (cmat_ptr != 0) { var rc0: i64 = munmap(cmat_ptr, cmat_bytes); if (rc0 < 0) { g_state[22] = 2; } }
            g_state[22] = 2;
            return 4;
        }
        i = i + 1;
    }

    var fid: i64 = 0;
    while (fid < fcnt) {
        var fb: i64 = fid * 8;
        var fslots: i64 = func_get(fb + 3);
        var fbytes: i64 = func_get(fb + 4);
        var ir_start: i64 = func_get(fb + 5);
        var ir_cnt: i64 = func_get(fb + 6);

        // Allocate dynamic per-function const trackers (no 2048-slot cap)
        var mc_ic_ptr: i64 = 0;
        var mc_cv_ptr: i64 = 0;
        if (fslots > 0) {
            mc_ic_ptr = mmap(0, fslots, 3, 34, 0 - 1, 0);
            mc_cv_ptr = mmap(0, fslots * 8, 3, 34, 0 - 1, 0);
            if (mc_ic_ptr < 0) { mc_ic_ptr = 0; }
            if (mc_cv_ptr < 0) { mc_cv_ptr = 0; }
        }

        // Compute Used bytes from symbols belonging to this function
        var used_bytes: i64 = 0;
        var scnt: i64 = g_state[8];
        var s: i64 = 0;
        while (s < scnt) {
            var sb: i64 = s * 8;
            if (sym_get(sb + 4) == fid) {
                var sk: i64 = sym_get(sb + 0);
                var eb: i64 = mc_type_bytes(sym_get(sb + 1));
                if (sk == 5) {
                    var alen: i64 = cc_lo(sym_get(sb + 7));
                    used_bytes = used_bytes + (alen * eb);
                } else {
                    used_bytes = used_bytes + eb;
                }
            }
            s = s + 1;
        }

        // Walk IR for const div/mod 0, const array bounds, and call graph edges
        var k: i64 = ir_start;
        var kend: i64 = ir_start + ir_cnt;
        while (k < kend) {
            var op: i64 = ir_op(k);
            var dst: i64 = ir_dst(k);
            var s1: i64 = ir_src1(k);
            var s2: i64 = ir_src2(k);
            var imm: i64 = ir_imm(k);

            if (op == 4 && dst >= 0 && dst < fslots && mc_ic_ptr != 0 && mc_cv_ptr != 0) {
                store_u8(mc_ic_ptr + dst, 1);
                store_i64(mc_cv_ptr + dst * 8, imm);
            }
            if (op == 5 && dst >= 0 && dst < fslots && mc_ic_ptr != 0 && mc_cv_ptr != 0) {
                if (s1 >= 0 && s1 < fslots && load_u8(mc_ic_ptr + s1) == 1) {
                    store_u8(mc_ic_ptr + dst, 1);
                    store_i64(mc_cv_ptr + dst * 8, load_i64(mc_cv_ptr + s1 * 8));
                } else {
                    store_u8(mc_ic_ptr + dst, 0);
                }
            }
            if (op == 9 && s2 >= 0 && s2 < fslots && mc_ic_ptr != 0 && mc_cv_ptr != 0 && load_u8(mc_ic_ptr + s2) == 1 && load_i64(mc_cv_ptr + s2 * 8) == 0) {
                diag_add_error(301, 3, 1, 1, 1); // E301: const div by zero
            }
            if (op == 10 && s2 >= 0 && s2 < fslots && mc_ic_ptr != 0 && mc_cv_ptr != 0 && load_u8(mc_ic_ptr + s2) == 1 && load_i64(mc_cv_ptr + s2 * 8) == 0) {
                diag_add_error(302, 3, 1, 1, 1); // E302: const mod by zero
            }
            // Array bounds check on const index
            if ((op == 31 || op == 32 || op == 33 || op == 34 || op == 35) &&
                s1 >= 0 && s1 < fslots && mc_ic_ptr != 0 && mc_cv_ptr != 0 && load_u8(mc_ic_ptr + s1) == 1) {
                var idxv: i64 = load_i64(mc_cv_ptr + s1 * 8);
                if (idxv < 0 || idxv >= imm) {
                    diag_add_error(305, 3, 1, 1, 1); // E305: const array OOB
                }
            }
            // Record call graph edge
            if (op == 22 && s1 >= 0 && s1 < fcnt && cmat_ptr != 0) {
                store_u8(cmat_ptr + fid * fcnt + s1, 1);
            }

            k = k + 1;
        }

        if (mc_ic_ptr != 0) { var rmc1: i64 = munmap(mc_ic_ptr, fslots); if (rmc1 < 0) { g_state[36] = 1; } }
        if (mc_cv_ptr != 0) { var rmc2: i64 = munmap(mc_cv_ptr, fslots * 8); if (rmc2 < 0) { g_state[36] = 1; } }

        var rb: i64 = fid * 8;
        if (!mrep_set(rb + 0, fbytes)) { g_state[36] = 1; }
        if (!mrep_set(rb + 1, used_bytes)) { g_state[36] = 1; }
        if (fbytes >= used_bytes) {
            if (!mrep_set(rb + 2, fbytes - used_bytes)) { g_state[36] = 1; }
        } else {
            if (!mrep_set(rb + 2, 0)) { g_state[36] = 1; }
        }
        if (!mrep_set(rb + 3, 0)) { g_state[36] = 1; }

        fid = fid + 1;
    }

    // Floyd-Warshall transitive closure for recursion detection
    var n: i64 = fcnt;
    var fk: i64 = 0;
    while (fk < n && cmat_ptr != 0) {
        var fi: i64 = 0;
        while (fi < n) {
            if (load_u8(cmat_ptr + fi * fcnt + fk) != 0) {
                var fj: i64 = 0;
                while (fj < n) {
                    if (load_u8(cmat_ptr + fk * fcnt + fj) != 0) {
                        store_u8(cmat_ptr + fi * fcnt + fj, 1);
                    }
                    fj = fj + 1;
                }
            }
            fi = fi + 1;
        }
        fk = fk + 1;
    }

    var rf: i64 = 0;
    while (rf < n && cmat_ptr != 0) {
        if (load_u8(cmat_ptr + rf * fcnt + rf) != 0) {
            if (!mrep_set(rf * 8 + 3, 1)) { g_state[36] = 1; } // UNBOUNDED (recursion)
        }
        rf = rf + 1;
    }

    if (cmat_ptr != 0) {
        var rc1: i64 = munmap(cmat_ptr, cmat_bytes);
        if (rc1 < 0) { g_state[36] = 1; }
    }

    // W301: unused local variables
    var si2: i64 = 0;
    var scnt2: i64 = g_state[8];
    while (si2 < scnt2) {
        var sb2: i64 = si2 * 8;
        var sk2: i64 = sym_get(sb2 + 0);
        if ((sk2 == 1 || sk2 == 2 || sk2 == 5) && (sym_get(sb2 + 5) & 1) == 0) {
            diag_add_warn(301, 3, 1, 1, 1);
        }
        si2 = si2 + 1;
    }

    if (diag_has_errors()) {
        g_state[22] = 2;
        return 4;
    }

    g_state[18] = fnv1a_chain_id3(g_state[17]);
    g_state[22] = 1;
    return 0;
}
