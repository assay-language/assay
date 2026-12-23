// Assay v0.2 Self-Hosted Compiler — Stage 17a: Memory Checker, Floyd-Warshall & ID3
// Reads ast_buf, sym_buf, type_buf, func_buf, ir_buf.
// Writes mem_report_buf, call_matrix, g_state[18] (ID3), g_state[22] (stage4_status).

var mc_is_const: array[u8, 2048] = [0; 2048];
var mc_cval: array[i64, 2048] = [0; 2048];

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
    var i: i64 = 0;
    while (i < 65536) {
        call_matrix[i] = 0;
        i = i + 1;
    }
    i = 0;
    while (i < 2048) {
        mem_report_buf[i] = 0;
        i = i + 1;
    }

    var fid: i64 = 0;
    while (fid < fcnt) {
        var fb: i64 = fid * 8;
        var fslots: i64 = func_buf[fb + 3];
        var fbytes: i64 = func_buf[fb + 4];
        var ir_start: i64 = func_buf[fb + 5];
        var ir_cnt: i64 = func_buf[fb + 6];

        // Clear slot const tracker for this function
        var si: i64 = 0;
        while (si < fslots && si < 2048) {
            mc_is_const[si] = 0;
            mc_cval[si] = 0;
            si = si + 1;
        }

        // Compute Used bytes from symbols belonging to this function
        var used_bytes: i64 = 0;
        var scnt: i64 = g_state[8];
        var s: i64 = 0;
        while (s < scnt) {
            var sb: i64 = s * 8;
            if (sym_buf[sb + 4] == fid) {
                var sk: i64 = sym_buf[sb + 0];
                var eb: i64 = mc_type_bytes(sym_buf[sb + 1]);
                if (sk == 5) {
                    var alen: i64 = cc_lo(sym_buf[sb + 7]);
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

            if (op == 4 && dst >= 0 && dst < 2048) {
                mc_is_const[dst] = 1;
                mc_cval[dst] = imm;
            }
            if (op == 5 && dst >= 0 && dst < 2048) {
                if (s1 >= 0 && s1 < 2048 && mc_is_const[s1] == 1) {
                    mc_is_const[dst] = 1;
                    mc_cval[dst] = mc_cval[s1];
                } else {
                    mc_is_const[dst] = 0;
                }
            }
            if (op == 9 && s2 >= 0 && s2 < 2048 && mc_is_const[s2] == 1 && mc_cval[s2] == 0) {
                diag_add_error(301, 3, 1, 1, 1); // E301: const div by zero
            }
            if (op == 10 && s2 >= 0 && s2 < 2048 && mc_is_const[s2] == 1 && mc_cval[s2] == 0) {
                diag_add_error(302, 3, 1, 1, 1); // E302: const mod by zero
            }
            // Array bounds check on const index
            if ((op == 31 || op == 32 || op == 33 || op == 34 || op == 35) &&
                s1 >= 0 && s1 < 2048 && mc_is_const[s1] == 1) {
                var idxv: i64 = mc_cval[s1];
                if (idxv < 0 || idxv >= imm) {
                    diag_add_error(305, 3, 1, 1, 1); // E305: const array OOB
                }
            }
            // Record call graph edge
            if (op == 22 && s1 >= 0 && s1 < 256 && fid < 256) {
                call_matrix[fid * 256 + s1] = 1;
            }

            k = k + 1;
        }

        var rb: i64 = fid * 8;
        mem_report_buf[rb + 0] = fbytes;
        mem_report_buf[rb + 1] = used_bytes;
        if (fbytes >= used_bytes) {
            mem_report_buf[rb + 2] = fbytes - used_bytes;
        } else {
            mem_report_buf[rb + 2] = 0;
        }
        mem_report_buf[rb + 3] = 0;

        fid = fid + 1;
    }

    // Floyd-Warshall transitive closure for recursion detection
    var n: i64 = fcnt;
    if (n > 256) { n = 256; }
    var fk: i64 = 0;
    while (fk < n) {
        var fi: i64 = 0;
        while (fi < n) {
            if (call_matrix[fi * 256 + fk] != 0) {
                var fj: i64 = 0;
                while (fj < n) {
                    if (call_matrix[fk * 256 + fj] != 0) {
                        call_matrix[fi * 256 + fj] = 1;
                    }
                    fj = fj + 1;
                }
            }
            fi = fi + 1;
        }
        fk = fk + 1;
    }

    var rf: i64 = 0;
    while (rf < n) {
        if (call_matrix[rf * 256 + rf] != 0) {
            mem_report_buf[rf * 8 + 3] = 1; // UNBOUNDED (recursion)
        }
        rf = rf + 1;
    }

    // W301: unused local variables
    var si2: i64 = 0;
    var scnt2: i64 = g_state[8];
    while (si2 < scnt2) {
        var sb2: i64 = si2 * 8;
        var sk2: i64 = sym_buf[sb2 + 0];
        if ((sk2 == 1 || sk2 == 2 || sk2 == 5) && (sym_buf[sb2 + 5] & 1) == 0) {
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
