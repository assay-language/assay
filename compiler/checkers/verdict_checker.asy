// Assay v0.2 Self-Hosted Compiler — Stage 17b: Final Verdict Checker
// Independently recomputes ID1 -> ID2 -> ID3, audits IR opcodes & operands,
// supports --test-tamper-ir (g_state[4]), and sets hard gate g_state[24] (verdict_ok).

function vc_audit_ir(): bool {
    var cnt: i64 = g_state[11];
    var i: i64 = 0;
    while (i < cnt) {
        var op: i64 = ir_op(i);
        if (op < 1 || op > 55) {
            diag_add_error(402, 4, 1, 1, 1);
            return false;
        }
        if (op == 4 && ir_dst(i) < 0) {
            diag_add_error(402, 4, 1, 1, 1);
            return false;
        }
        if ((op == 31 || op == 32 || op == 33 || op == 34 || op == 35) && ir_imm(i) <= 0) {
            diag_add_error(402, 4, 1, 1, 1);
            return false;
        }
        if (op == 47 && (ir_dst(i) < 0 || ir_src1(i) < 0 || ir_src2(i) < 2 || ir_imm(i) < 0)) {
            diag_add_error(402, 4, 1, 1, 1);
            return false;
        }
        i = i + 1;
    }
    return true;
}

function verdict_checker_run(): i64 {
    g_state[24] = 0;

    // Require all 4 earlier stages passed
    if (g_state[19] != 1 || g_state[20] != 1 || g_state[21] != 1 || g_state[22] != 1) {
        diag_add_error(401, 4, 0, 0, 0);
        g_state[23] = 2;
        return 5;
    }

    // Optional --test-tamper-ir: flip a bit in IR before re-verifying ID3
    if (g_state[4] != 0 && g_state[11] > 0) {
        ir_buf[0] = ir_buf[0] ^ 1;
    }

    // Independent hash chain recomputation
    var h1: i64 = fnv1a_chain_id1();
    if (h1 != g_state[16]) {
        diag_add_error(401, 4, 0, 0, 0);
        g_state[23] = 2;
        return 5;
    }
    var h2: i64 = fnv1a_chain_id2(h1);
    if (h2 != g_state[17]) {
        diag_add_error(401, 4, 0, 0, 0);
        g_state[23] = 2;
        return 5;
    }
    var h3: i64 = fnv1a_chain_id3(h2);
    if (h3 != g_state[18]) {
        diag_add_error(401, 4, 0, 0, 0);
        g_state[23] = 2;
        return 5;
    }

    // Independent IR audit
    if (!vc_audit_ir()) {
        g_state[23] = 2;
        return 5;
    }

    g_state[23] = 1;
    g_state[24] = 1;
    return 0;
}
