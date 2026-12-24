// Assay v0.3 Self-Hosted Compiler — Linux AArch64 (ARM64) Codegen (Zero libc)
// Hard gate: emits nothing unless g_state[24] (verdict_ok) == 1.
// Uses AAPCS64 (x0-x5 args, x0 ret, x9/x10 work, x11/x12 scratch, x29 fp, x30 lr).
// Compatible with both v0.3 seed and archived Stage-0 (uses cg_b byte emission only).

function a64_nl(): void { asm_emit_byte(10); return; }
function a64_sp(): void { asm_emit_byte(32); return; }
function a64_cm(): void { asm_emit_byte(44); asm_emit_byte(32); return; }
function a64_int(n: i64): void { asm_emit_i64(n); return; }

function a64_x(r: i64): void {
    cg_b(120); a64_int(r);
    return;
}

function a64_w(r: i64): void {
    cg_b(119); a64_int(r);
    return;
}

function a64_sp_reg(): void {
    cg_b(115); cg_b(112);
    return;
}

function a64_svc(): void {
    // svc #0
    cg_b(115); cg_b(118); cg_b(99); cg_b(32); cg_b(35); cg_b(48); a64_nl();
    return;
}

function a64_ret(): void {
    cg_b(114); cg_b(101); cg_b(116); a64_nl();
    return;
}

function a64_mov_rr(dst: i64, src: i64): void {
    // mov x<dst>, x<src>
    cg_b(109); cg_b(111); cg_b(118); a64_sp();
    a64_x(dst); a64_cm(); a64_x(src); a64_nl();
    return;
}

function a64_mov_imm(reg: i64, imm: i64): void {
    // Full 64-bit immediate load via movz (+ up to 3 movk)
    var c0: i64 = imm & 65535;
    // movz x<reg>, #<c0>
    cg_b(109); cg_b(111); cg_b(118); cg_b(122); a64_sp();
    a64_x(reg); a64_cm(); cg_b(35); a64_int(c0); a64_nl();
    if (imm >= 0 && imm <= 65535) {
        return;
    }
    var c1: i64 = (imm >> 16) & 65535;
    var c2: i64 = (imm >> 32) & 65535;
    var c3: i64 = (imm >> 48) & 65535;
    if (c1 != 0) {
        cg_b(109); cg_b(111); cg_b(118); cg_b(107); a64_sp();
        a64_x(reg); a64_cm(); cg_b(35); a64_int(c1); a64_cm();
        cg_b(108); cg_b(115); cg_b(108); a64_sp(); cg_b(35); a64_int(16); a64_nl();
    }
    if (c2 != 0) {
        cg_b(109); cg_b(111); cg_b(118); cg_b(107); a64_sp();
        a64_x(reg); a64_cm(); cg_b(35); a64_int(c2); a64_cm();
        cg_b(108); cg_b(115); cg_b(108); a64_sp(); cg_b(35); a64_int(32); a64_nl();
    }
    if (c3 != 0) {
        cg_b(109); cg_b(111); cg_b(118); cg_b(107); a64_sp();
        a64_x(reg); a64_cm(); cg_b(35); a64_int(c3); a64_cm();
        cg_b(108); cg_b(115); cg_b(108); a64_sp(); cg_b(35); a64_int(48); a64_nl();
    }
    return;
}

function a64_slot_addr_x11(slot: i64): void {
    // x11 = x29 - (slot + 1) * 8 (handles arbitrary stack frame sizes)
    a64_mov_imm(11, (slot + 1) * 8);
    // sub x11, x29, x11
    cg_b(115); cg_b(117); cg_b(98); a64_sp();
    a64_x(11); a64_cm(); a64_x(29); a64_cm(); a64_x(11); a64_nl();
    return;
}

function a64_load_reg(slot: i64, reg: i64): void {
    a64_slot_addr_x11(slot);
    // ldr x<reg>, [x11]
    cg_b(108); cg_b(100); cg_b(114); a64_sp();
    a64_x(reg); a64_cm(); cg_b(91); a64_x(11); cg_b(93); a64_nl();
    return;
}

function a64_store_reg(slot: i64, reg: i64): void {
    a64_slot_addr_x11(slot);
    // str x<reg>, [x11]
    cg_b(115); cg_b(116); cg_b(114); a64_sp();
    a64_x(reg); a64_cm(); cg_b(91); a64_x(11); cg_b(93); a64_nl();
    return;
}

function a64_adrp_sym_num(reg: i64, prefix1: u8, prefix2: u8, prefix3: u8, id: i64): void {
    // adrp x<reg>, <p><id>
    cg_b(97); cg_b(100); cg_b(114); cg_b(112); a64_sp();
    a64_x(reg); a64_cm();
    if (prefix1 != 0) { cg_b(prefix1); }
    if (prefix2 != 0) { cg_b(prefix2); }
    if (prefix3 != 0) { cg_b(prefix3); }
    a64_int(id); a64_nl();
    // add x<reg>, x<reg>, :lo12:<p><id>
    cg_b(97); cg_b(100); cg_b(100); a64_sp();
    a64_x(reg); a64_cm(); a64_x(reg); a64_cm();
    cg_b(58); cg_b(108); cg_b(111); cg_b(49); cg_b(50); cg_b(58);
    if (prefix1 != 0) { cg_b(prefix1); }
    if (prefix2 != 0) { cg_b(prefix2); }
    if (prefix3 != 0) { cg_b(prefix3); }
    a64_int(id); a64_nl();
    return;
}

function a64_bl_lbl(prefix: u8, id: i64): void {
    // bl <prefix><id>
    cg_b(98); cg_b(108); a64_sp(); cg_b(prefix); a64_int(id); a64_nl();
    return;
}

function a64_b_local(fid: i64, lbl: i64): void {
    // b .L<fid>_<lbl>
    cg_b(98); a64_sp(); cg_b(46); cg_b(76); a64_int(fid); cg_b(95); a64_int(lbl); a64_nl();
    return;
}

function a64_emit_oob_check(len: i64): void {
    // x10 = idx; cmp x10, x11; b.hs rt_oob
    a64_mov_imm(11, len);
    cg_b(99); cg_b(109); cg_b(112); a64_sp(); a64_x(10); a64_cm(); a64_x(11); a64_nl();
    cg_b(98); cg_b(46); cg_b(104); cg_b(115); a64_sp();
    cg_b(114); cg_b(116); cg_b(95); cg_b(111); cg_b(111); cg_b(98); a64_nl();
    return;
}

function a64_emit_text_header(): void {
    // .text\n.globl _start\n_start:\n
    cg_b(46);cg_b(116);cg_b(101);cg_b(120);cg_b(116);a64_nl();
    cg_b(46);cg_b(103);cg_b(108);cg_b(111);cg_b(98);cg_b(108);cg_b(32);cg_b(95);cg_b(115);cg_b(116);cg_b(97);cg_b(114);cg_b(116);a64_nl();
    cg_b(95);cg_b(115);cg_b(116);cg_b(97);cg_b(114);cg_b(116);cg_b(58);a64_nl();
    // ldr x9, [sp]; adrp x10, rt_argc; str x9, [x10, :lo12:rt_argc]
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(93);a64_nl();
    // add x9, sp, #8; adrp x10, rt_argv; str x9, [x10, :lo12:rt_argv]
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(56);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);cg_b(93);a64_nl();
    // mov x9, #-1; rt_rfd = -1; rt_wfd = -1
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    // bl f<main_id>
    a64_bl_lbl(102, g_state[10]);
    // Flush write buffer preserving main return code in x0
    cg_b(115);cg_b(116);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);cg_b(54);cg_b(93);cg_b(33);a64_nl();
    cg_b(98);cg_b(108);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(108);cg_b(117);cg_b(115);cg_b(104);a64_nl();
    cg_b(108);cg_b(100);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);a64_nl();
    // mov x8, #93; svc #0 (exit)
    a64_mov_imm(8, 93);
    a64_svc();
    return;
}

function a64_emit_binop(op: i64): void {
    // lhs = x9, rhs = x10 -> result in x9
    if (op == 6) {
        cg_b(97); cg_b(100); cg_b(100); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
        return;
    }
    if (op == 7) {
        cg_b(115); cg_b(117); cg_b(98); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
        return;
    }
    if (op == 8) {
        cg_b(109); cg_b(117); cg_b(108); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
        return;
    }
    if (op == 9) {
        // sdiv x9, x9, x10
        cg_b(115); cg_b(100); cg_b(105); cg_b(118); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
        return;
    }
    if (op == 10) {
        // sdiv x11, x9, x10; msub x9, x11, x10, x9
        cg_b(115); cg_b(100); cg_b(105); cg_b(118); a64_sp(); a64_x(11); a64_cm(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
        cg_b(109); cg_b(115); cg_b(117); cg_b(98); a64_sp(); a64_x(9); a64_cm(); a64_x(11); a64_cm(); a64_x(10); a64_cm(); a64_x(9); a64_nl();
        return;
    }
    if (op == 25) {
        cg_b(97); cg_b(110); cg_b(100); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
        return;
    }
    if (op == 26) {
        cg_b(111); cg_b(114); cg_b(114); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
        return;
    }
    if (op == 27) {
        cg_b(101); cg_b(111); cg_b(114); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
        return;
    }
    if (op == 29) {
        cg_b(108); cg_b(115); cg_b(108); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
        return;
    }
    if (op == 30) {
        cg_b(108); cg_b(115); cg_b(114); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
        return;
    }
    // Comparisons: cmp x9, x10; cset x9, <cond>
    cg_b(99); cg_b(109); cg_b(112); a64_sp(); a64_x(9); a64_cm(); a64_x(10); a64_nl();
    cg_b(99); cg_b(115); cg_b(101); cg_b(116); a64_sp(); a64_x(9); a64_cm();
    if (op == 12) { cg_b(101); cg_b(113); }
    if (op == 13) { cg_b(110); cg_b(101); }
    if (op == 14) { cg_b(108); cg_b(116); }
    if (op == 15) { cg_b(108); cg_b(101); }
    if (op == 16) { cg_b(103); cg_b(116); }
    if (op == 17) { cg_b(103); cg_b(101); }
    a64_nl();
    return;
}

function a64_emit_func_ir(fid: i64): void {
    var fb: i64 = fid * 8;
    var pcnt: i64 = func_get(fb + 2);
    var fbytes: i64 = func_get(fb + 4);
    var start: i64 = func_get(fb + 5);
    var cnt: i64 = func_get(fb + 6);
    var end: i64 = start + cnt;

    // Round frame size up to 16-byte alignment (AAPCS64 requirement)
    var afb: i64 = fbytes;
    if (afb % 16 != 0) {
        afb = afb + (16 - (afb % 16));
    }

    // f<fid>:\n stp x29, x30, [sp, #-16]!\n mov x29, sp
    cg_b(102); a64_int(fid); cg_b(58); a64_nl();
    cg_b(115);cg_b(116);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);cg_b(54);cg_b(93);cg_b(33);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(115);cg_b(112);a64_nl();
    if (afb > 0) {
        a64_mov_imm(11, afb);
        // sub sp, sp, x11
        cg_b(115); cg_b(117); cg_b(98); a64_sp();
        a64_sp_reg(); a64_cm(); a64_sp_reg(); a64_cm(); a64_x(11); a64_nl();
    }

    var pi: i64 = 0;
    while (pi < pcnt) {
        a64_store_reg(pi, pi);
        pi = pi + 1;
    }

    var arg_stk: array[i64, 64] = [0; 64];
    var arg_sp: i64 = 0;
    var i: i64 = start;
    while (i < end) {
        var op: i64 = ir_op(i);
        var ty: i64 = ir_ty(i);
        var dst: i64 = ir_dst(i);
        var s1: i64 = ir_src1(i);
        var s2: i64 = ir_src2(i);
        var imm: i64 = ir_imm(i);

        if (op == 3) {
            cg_b(46); cg_b(76); a64_int(fid); cg_b(95); a64_int(dst); cg_b(58); a64_nl();
        }
        if (op == 4) {
            a64_mov_imm(9, imm);
            a64_store_reg(dst, 9);
        }
        if (op == 5) {
            a64_load_reg(s1, 9);
            a64_store_reg(dst, 9);
        }
        if ((op >= 6 && op <= 10) || (op >= 12 && op <= 17) || (op >= 25 && op <= 27) || op == 29 || op == 30) {
            a64_load_reg(s1, 9);
            a64_load_reg(s2, 10);
            a64_emit_binop(op);
            a64_store_reg(dst, 9);
        }
        if (op == 11) {
            a64_load_reg(s1, 9);
            // neg x9, x9
            cg_b(110); cg_b(101); cg_b(103); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_nl();
            a64_store_reg(dst, 9);
        }
        if (op == 18) {
            a64_load_reg(s1, 9);
            // eor x9, x9, #1
            cg_b(101); cg_b(111); cg_b(114); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); cg_b(35); cg_b(49); a64_nl();
            a64_store_reg(dst, 9);
        }
        if (op == 28) {
            a64_load_reg(s1, 9);
            // mvn x9, x9
            cg_b(109); cg_b(118); cg_b(110); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_nl();
            if (ty == 2) {
                cg_b(97); cg_b(110); cg_b(100); a64_sp(); a64_x(9); a64_cm(); a64_x(9); a64_cm(); cg_b(35); a64_int(255); a64_nl();
            }
            a64_store_reg(dst, 9);
        }
        if (op == 19) {
            a64_b_local(fid, dst);
        }
        if (op == 20) {
            a64_load_reg(s1, 9);
            // cbz x9, .L<fid>_<dst>
            cg_b(99); cg_b(98); cg_b(122); a64_sp(); a64_x(9); a64_cm();
            cg_b(46); cg_b(76); a64_int(fid); cg_b(95); a64_int(dst); a64_nl();
        }
        if (op == 21) {
            if (arg_sp >= 0 && arg_sp < 64) { arg_stk[arg_sp] = s1; arg_sp = arg_sp + 1; }
        }
        if (op == 22) {
            var base_sp: i64 = arg_sp - s2;
            if (base_sp < 0) { base_sp = 0; }
            var ai: i64 = 0;
            while (ai < s2 && ai < 6) {
                a64_load_reg(arg_stk[base_sp + ai], ai);
                ai = ai + 1;
            }
            arg_sp = base_sp;
            a64_bl_lbl(102, s1);
            if (dst >= 0) { a64_store_reg(dst, 0); }
        }
        if (op == 23) {
            if (s1 >= 0) { a64_load_reg(s1, 0); }
            cg_b(98); a64_sp(); cg_b(46); cg_b(69); a64_int(fid); a64_nl();
        }
        if (op == 24) {
            a64_load_reg(s1, 0);
            cg_b(98); cg_b(108); a64_sp(); cg_b(114); cg_b(116); cg_b(95); cg_b(119); cg_b(105); a64_nl();
        }
        if (op == 31 || op == 33) {
            // OP_ARR_INIT / OP_ARR_STORE: base=dst, idx=s1, val=s2, len=imm
            a64_load_reg(s1, 10);
            a64_emit_oob_check(imm);
            a64_load_reg(s2, 9);
            a64_slot_addr_x11(dst);
            // lsl x12, x10, #3; sub x11, x11, x12; str x9, [x11]
            cg_b(108); cg_b(115); cg_b(108); a64_sp(); a64_x(12); a64_cm(); a64_x(10); a64_cm(); cg_b(35); cg_b(51); a64_nl();
            cg_b(115); cg_b(117); cg_b(98); a64_sp(); a64_x(11); a64_cm(); a64_x(11); a64_cm(); a64_x(12); a64_nl();
            cg_b(115); cg_b(116); cg_b(114); a64_sp(); a64_x(9); a64_cm(); cg_b(91); a64_x(11); cg_b(93); a64_nl();
        }
        if (op == 32) {
            // OP_ARR_LOAD: dst=res, idx=s1, base=s2, len=imm
            a64_load_reg(s1, 10);
            a64_emit_oob_check(imm);
            a64_slot_addr_x11(s2);
            cg_b(108); cg_b(115); cg_b(108); a64_sp(); a64_x(12); a64_cm(); a64_x(10); a64_cm(); cg_b(35); cg_b(51); a64_nl();
            cg_b(115); cg_b(117); cg_b(98); a64_sp(); a64_x(11); a64_cm(); a64_x(11); a64_cm(); a64_x(12); a64_nl();
            cg_b(108); cg_b(100); cg_b(114); a64_sp(); a64_x(9); a64_cm(); cg_b(91); a64_x(11); cg_b(93); a64_nl();
            a64_store_reg(dst, 9);
        }
        if (op == 34) {
            // OP_SARR_LOAD: dst=res, idx=s1, sarr=s2, len=imm
            a64_load_reg(s1, 10);
            a64_emit_oob_check(imm);
            a64_adrp_sym_num(11, 115, 0, 0, s2);
            if (ty == 2) {
                cg_b(108); cg_b(100); cg_b(114); cg_b(98); a64_sp();
                a64_w(9); a64_cm(); cg_b(91); a64_x(11); a64_cm(); a64_x(10); cg_b(93); a64_nl();
            } else {
                cg_b(108); cg_b(115); cg_b(108); a64_sp(); a64_x(12); a64_cm(); a64_x(10); a64_cm(); cg_b(35); cg_b(51); a64_nl();
                cg_b(108); cg_b(100); cg_b(114); a64_sp();
                a64_x(9); a64_cm(); cg_b(91); a64_x(11); a64_cm(); a64_x(12); cg_b(93); a64_nl();
            }
            a64_store_reg(dst, 9);
        }
        if (op == 35) {
            // OP_SARR_STORE: sarr=dst, idx=s1, val=s2, len=imm
            a64_load_reg(s1, 10);
            a64_emit_oob_check(imm);
            a64_load_reg(s2, 9);
            a64_adrp_sym_num(11, 115, 0, 0, dst);
            if (ty == 2) {
                cg_b(115); cg_b(116); cg_b(114); cg_b(98); a64_sp();
                a64_w(9); a64_cm(); cg_b(91); a64_x(11); a64_cm(); a64_x(10); cg_b(93); a64_nl();
            } else {
                cg_b(108); cg_b(115); cg_b(108); a64_sp(); a64_x(12); a64_cm(); a64_x(10); a64_cm(); cg_b(35); cg_b(51); a64_nl();
                cg_b(115); cg_b(116); cg_b(114); a64_sp();
                a64_x(9); a64_cm(); cg_b(91); a64_x(11); a64_cm(); a64_x(12); cg_b(93); a64_nl();
            }
        }
        if ((op >= 36 && op <= 46) || (op >= 48 && op <= 56)) {
            var bbase: i64 = arg_sp - s1;
            if (bbase < 0) { bbase = 0; }
            var bi: i64 = 0;
            while (bi < s1 && bi < 6) {
                a64_load_reg(arg_stk[bbase + bi], bi);
                bi = bi + 1;
            }
            arg_sp = bbase;
            cg_b(98); cg_b(108); a64_sp(); cg_b(114); cg_b(116); cg_b(95); cg_b(98); a64_int(op); a64_nl();
            if (dst >= 0) { a64_store_reg(dst, 0); }
        }
        if (op == 47) {
            // OP_STR_CONST: adrp x9, str_d<imm>; add x9, x9, :lo12:str_d<imm>
            cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);
            cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(100);a64_int(imm);a64_nl();
            cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);
            cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);
            cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(100);a64_int(imm);a64_nl();
            a64_store_reg(dst, 9);
        }
        i = i + 1;
    }

    // .E<fid>:\n mov sp, x29\n ldp x29, x30, [sp], #16\n ret
    cg_b(46); cg_b(69); a64_int(fid); cg_b(58); a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(120);cg_b(50);cg_b(57);a64_nl();
    cg_b(108);cg_b(100);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);a64_nl();
    a64_ret();
    return;
}

function a64_emit_rodata(): void {
    if (g_state[40] <= 0) {
        return;
    }
    cg_b(46);cg_b(115);cg_b(101);cg_b(99);cg_b(116);cg_b(105);cg_b(111);cg_b(110);cg_b(32);cg_b(46);cg_b(114);cg_b(111);cg_b(100);cg_b(97);cg_b(116);cg_b(97);a64_nl();
    var cnt: i64 = g_state[11];
    var i: i64 = 0;
    while (i < cnt) {
        if (ir_op(i) == 47) {
            var off: i64 = ir_src1(i);
            var len: i64 = ir_src2(i);
            var sid: i64 = ir_imm(i);
            var p: i64 = off + 1;
            var pend: i64 = off + len - 1;
            var dlen: i64 = 0;
            while (p < pend) {
                if (cc_src_byte(p) == 92 && p + 1 < pend) { p = p + 2; }
                else { p = p + 1; }
                dlen = dlen + 1;
            }
            // .align 3 (8-byte alignment on AArch64 gas)
            cg_b(46);cg_b(97);cg_b(108);cg_b(105);cg_b(103);cg_b(110);cg_b(32);cg_b(51);a64_nl();
            cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(100);a64_int(sid);cg_b(58);a64_nl();
            cg_b(46);cg_b(113);cg_b(117);cg_b(97);cg_b(100);cg_b(32);cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(98);a64_int(sid);a64_nl();
            cg_b(46);cg_b(113);cg_b(117);cg_b(97);cg_b(100);cg_b(32);a64_int(dlen);a64_nl();
            cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(98);a64_int(sid);cg_b(58);a64_nl();
            p = off + 1;
            while (p < pend) {
                var ch: i64 = cc_src_byte(p);
                if (ch == 92 && p + 1 < pend) {
                    var esc: i64 = cc_src_byte(p + 1);
                    if (esc == 110) { ch = 10; } else { ch = esc; }
                    p = p + 2;
                } else {
                    p = p + 1;
                }
                cg_b(46);cg_b(98);cg_b(121);cg_b(116);cg_b(101);cg_b(32);a64_int(ch);a64_nl();
            }
        }
        i = i + 1;
    }
    return;
}

function a64_emit_bss(): void {
    cg_b(46);cg_b(98);cg_b(115);cg_b(115);a64_nl();
    cg_b(46);cg_b(97);cg_b(108);cg_b(105);cg_b(103);cg_b(110);cg_b(32);cg_b(51);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(98);cg_b(117);cg_b(102);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(54);cg_b(53);cg_b(53);cg_b(51);cg_b(54);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(98);cg_b(117);cg_b(102);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(54);cg_b(53);cg_b(53);cg_b(51);cg_b(54);a64_nl();

    var scnt: i64 = g_state[8];
    var s: i64 = 0;
    while (s < scnt) {
        var sb: i64 = s * 8;
        if (sym_get(sb + 0) == 6) {
            var sid: i64 = sym_get(sb + 2);
            var alen: i64 = cc_lo(sym_get(sb + 7));
            var eb: i64 = mc_type_bytes(sym_get(sb + 1));
            cg_b(115); a64_int(sid); cg_b(58); a64_sp();
            cg_b(46); cg_b(115); cg_b(112); cg_b(97); cg_b(99); cg_b(101); a64_sp();
            a64_int(alen * eb); a64_nl();
        }
        s = s + 1;
    }
    return;
}

function a64_emit_rt_helpers(): void {
    // rt_oob: exit(134)
    cg_b(114);cg_b(116);cg_b(95);cg_b(111);cg_b(111);cg_b(98);cg_b(58);a64_nl();
    a64_mov_imm(0, 134);
    a64_mov_imm(8, 93);
    a64_svc();
    // rt_b44: write_byte(x0) -> write(1, &b, 1)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(52);cg_b(58);a64_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(115);cg_b(112);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    a64_mov_imm(8, 64);
    a64_svc();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);a64_nl();
    a64_ret();
    // rt_b36: arg_count() -> rt_argc
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(51);cg_b(54);cg_b(58);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(93);a64_nl();
    a64_ret();
    // rt_b50: mmap(addr, len, prot, flags, fd, off) -> syscall 222
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(48);cg_b(58);a64_nl();
    a64_mov_imm(8, 222);
    a64_svc();
    a64_ret();
    // rt_b51: munmap(addr, len) -> syscall 215
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(49);cg_b(58);a64_nl();
    a64_mov_imm(8, 215);
    a64_svc();
    a64_ret();
    // rt_b52: load_u8(addr) -> u8: ldrb w0, [x0]; ret
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(50);cg_b(58);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(48);cg_b(93);a64_nl();
    a64_ret();
    // rt_b53: store_u8(addr, val) -> void: strb w1, [x0]; ret
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(51);cg_b(58);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(49);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(48);cg_b(93);a64_nl();
    a64_ret();
    // rt_b54: load_i64(addr) -> i64: ldr x0, [x0]; ret
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(52);cg_b(58);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(48);cg_b(93);a64_nl();
    a64_ret();
    // rt_b55: store_i64(addr, val) -> void: str x1, [x0]; ret
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(53);cg_b(58);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(48);cg_b(93);a64_nl();
    a64_ret();
    // rt_b56: syscall(num, a1, a2, a3, a4, a5) -> i64
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(54);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(56);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(49);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(50);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(51);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(120);cg_b(52);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(52);cg_b(44);cg_b(32);cg_b(120);cg_b(53);a64_nl();
    cg_b(115);cg_b(118);cg_b(99);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    a64_ret();
    // rt_b45: str_len(s)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(53);cg_b(58);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(56);cg_b(93);a64_nl();
    a64_ret();
    // rt_b46: str_byte(s, i)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(54);cg_b(58);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(56);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(57);a64_nl();
    cg_b(98);cg_b(46);cg_b(104);cg_b(115);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(111);cg_b(111);cg_b(98);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(48);cg_b(93);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(93);a64_nl();
    a64_ret();
    // rt_wi: write signed i64 decimal + newline to stdout
    cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(105);cg_b(58);a64_nl();
    cg_b(115);cg_b(116);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(52);cg_b(56);cg_b(93);cg_b(33);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(115);cg_b(112);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(35);cg_b(52);cg_b(55);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(119);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(48);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(50);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(49);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(103);cg_b(101);cg_b(32);cg_b(46);cg_b(119);cg_b(105);cg_b(48);a64_nl();
    cg_b(110);cg_b(101);cg_b(103);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(46);cg_b(119);cg_b(105);cg_b(48);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(52);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(48);a64_nl();
    cg_b(46);cg_b(119);cg_b(105);cg_b(49);cg_b(58);a64_nl();
    cg_b(117);cg_b(100);cg_b(105);cg_b(118);cg_b(32);cg_b(120);cg_b(53);cg_b(44);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(52);a64_nl();
    cg_b(109);cg_b(115);cg_b(117);cg_b(98);cg_b(32);cg_b(120);cg_b(54);cg_b(44);cg_b(32);cg_b(120);cg_b(53);cg_b(44);cg_b(32);cg_b(120);cg_b(52);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(119);cg_b(54);cg_b(44);cg_b(32);cg_b(119);cg_b(54);cg_b(44);cg_b(32);cg_b(35);cg_b(52);cg_b(56);a64_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(54);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(49);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(53);a64_nl();
    cg_b(99);cg_b(98);cg_b(110);cg_b(122);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(46);cg_b(119);cg_b(105);cg_b(49);a64_nl();
    cg_b(99);cg_b(98);cg_b(122);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(46);cg_b(119);cg_b(105);cg_b(50);a64_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(119);cg_b(54);cg_b(44);cg_b(32);cg_b(35);cg_b(52);cg_b(53);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(54);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(49);cg_b(93);a64_nl();
    cg_b(46);cg_b(119);cg_b(105);cg_b(50);cg_b(58);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(35);cg_b(52);cg_b(56);a64_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(49);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(56);cg_b(44);cg_b(32);cg_b(35);cg_b(54);cg_b(52);a64_nl();
    cg_b(115);cg_b(118);cg_b(99);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(108);cg_b(100);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);cg_b(44);cg_b(32);cg_b(35);cg_b(52);cg_b(56);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    // rt_wflush: flush rt_wbuf to rt_wfd
    cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(108);cg_b(117);cg_b(115);cg_b(104);cg_b(58);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(101);cg_b(32);cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(111);cg_b(107);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(98);cg_b(117);cg_b(102);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(98);cg_b(117);cg_b(102);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(108);cg_b(112);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(49);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(56);cg_b(44);cg_b(32);cg_b(35);cg_b(54);cg_b(52);a64_nl();
    cg_b(115);cg_b(118);cg_b(99);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(105);cg_b(111);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(98);cg_b(46);cg_b(101);cg_b(113);cg_b(32);cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(115);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(103);cg_b(116);cg_b(32);cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(108);cg_b(112);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(111);cg_b(107);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(105);cg_b(111);cg_b(101);cg_b(114);cg_b(114);cg_b(58);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_b(58);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    // rt_b37: arg_len(idx)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(51);cg_b(55);cg_b(58);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(97);cg_b(108);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(57);a64_nl();
    cg_b(98);cg_b(46);cg_b(103);cg_b(101);cg_b(32);cg_b(46);cg_b(97);cg_b(108);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);cg_b(93);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(108);cg_b(115);cg_b(108);cg_b(32);cg_b(35);cg_b(51);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(46);cg_b(97);cg_b(108);cg_b(95);cg_b(108);cg_b(112);cg_b(58);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(50);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(48);cg_b(93);a64_nl();
    cg_b(99);cg_b(98);cg_b(122);cg_b(32);cg_b(119);cg_b(50);cg_b(44);cg_b(32);cg_b(46);cg_b(97);cg_b(108);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(98);cg_b(32);cg_b(46);cg_b(97);cg_b(108);cg_b(95);cg_b(108);cg_b(112);a64_nl();
    cg_b(46);cg_b(97);cg_b(108);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(46);cg_b(97);cg_b(108);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    // rt_b38: arg_byte(idx, j)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(51);cg_b(56);cg_b(58);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(57);a64_nl();
    cg_b(98);cg_b(46);cg_b(103);cg_b(101);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);cg_b(93);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(108);cg_b(115);cg_b(108);cg_b(32);cg_b(35);cg_b(51);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(46);cg_b(97);cg_b(98);cg_b(95);cg_b(108);cg_b(112);cg_b(58);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(52);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(93);a64_nl();
    cg_b(99);cg_b(98);cg_b(122);cg_b(32);cg_b(119);cg_b(52);cg_b(44);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(120);cg_b(49);a64_nl();
    cg_b(98);cg_b(46);cg_b(101);cg_b(113);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(95);cg_b(111);cg_b(107);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(98);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(95);cg_b(108);cg_b(112);a64_nl();
    cg_b(46);cg_b(97);cg_b(98);cg_b(95);cg_b(111);cg_b(107);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(52);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(46);cg_b(97);cg_b(98);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    // rt_b39: file_open_read(idx)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(51);cg_b(57);cg_b(58);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(57);a64_nl();
    cg_b(98);cg_b(46);cg_b(103);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);cg_b(93);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(108);cg_b(115);cg_b(108);cg_b(32);cg_b(35);cg_b(51);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);cg_b(48);cg_b(48);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(56);cg_b(44);cg_b(32);cg_b(35);cg_b(53);cg_b(54);a64_nl();
    cg_b(115);cg_b(118);cg_b(99);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(93);a64_nl();
    cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    // rt_b40: file_open_write(idx)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(48);cg_b(58);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(57);a64_nl();
    cg_b(98);cg_b(46);cg_b(103);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);cg_b(93);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(108);cg_b(115);cg_b(108);cg_b(32);cg_b(35);cg_b(51);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);cg_b(48);cg_b(48);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(53);cg_b(55);cg_b(55);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(35);cg_b(52);cg_b(50);cg_b(48);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(56);cg_b(44);cg_b(32);cg_b(35);cg_b(53);cg_b(54);a64_nl();
    cg_b(115);cg_b(118);cg_b(99);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    // rt_b41: file_read(fd)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(49);cg_b(58);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(98);cg_b(97);cg_b(100);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(114);cg_b(101);cg_b(102);cg_b(105);cg_b(108);cg_b(108);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(49);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(49);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(98);cg_b(121);cg_b(116);cg_b(101);a64_nl();
    cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(114);cg_b(101);cg_b(102);cg_b(105);cg_b(108);cg_b(108);cg_b(58);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(98);cg_b(117);cg_b(102);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(98);cg_b(117);cg_b(102);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(54);cg_b(53);cg_b(53);cg_b(51);cg_b(54);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(56);cg_b(44);cg_b(32);cg_b(35);cg_b(54);cg_b(51);a64_nl();
    cg_b(115);cg_b(118);cg_b(99);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(101);cg_b(111);cg_b(102);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(98);cg_b(121);cg_b(116);cg_b(101);cg_b(58);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(98);cg_b(117);cg_b(102);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(98);cg_b(117);cg_b(102);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(101);cg_b(111);cg_b(102);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(93);a64_nl();
    cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(98);cg_b(97);cg_b(100);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    // rt_b42: file_write(fd, b)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(50);cg_b(58);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(98);cg_b(97);cg_b(100);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(115);cg_b(119);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(49);cg_b(44);cg_b(32);cg_b(35);cg_b(54);cg_b(53);cg_b(53);cg_b(51);cg_b(54);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(49);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(102);cg_b(97);cg_b(115);cg_b(116);a64_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(115);cg_b(119);cg_b(58);a64_nl();
    cg_b(115);cg_b(116);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(51);cg_b(50);cg_b(93);cg_b(33);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(115);cg_b(112);a64_nl();
    cg_b(115);cg_b(116);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);cg_b(93);a64_nl();
    cg_b(98);cg_b(108);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(108);cg_b(117);cg_b(115);cg_b(104);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(108);cg_b(100);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);cg_b(93);a64_nl();
    cg_b(108);cg_b(100);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);cg_b(44);cg_b(32);cg_b(35);cg_b(51);cg_b(50);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(102);cg_b(97);cg_b(115);cg_b(116);cg_b(58);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(98);cg_b(117);cg_b(102);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(98);cg_b(117);cg_b(102);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(49);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(50);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(98);cg_b(97);cg_b(100);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    // rt_b43: file_close(fd)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(51);cg_b(58);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(98);cg_b(97);cg_b(100);a64_nl();
    cg_b(115);cg_b(116);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(51);cg_b(50);cg_b(93);cg_b(33);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(115);cg_b(112);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);cg_b(93);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(50);cg_b(52);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(114);a64_nl();
    cg_b(98);cg_b(108);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(108);cg_b(117);cg_b(115);cg_b(104);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(50);cg_b(52);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);cg_b(93);a64_nl();
    cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(114);cg_b(58);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(115);cg_b(121);cg_b(115);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(93);a64_nl();
    cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(115);cg_b(121);cg_b(115);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(56);cg_b(44);cg_b(32);cg_b(35);cg_b(53);cg_b(55);a64_nl();
    cg_b(115);cg_b(118);cg_b(99);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(50);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(50);cg_b(52);cg_b(93);a64_nl();
    cg_b(108);cg_b(100);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);cg_b(44);cg_b(32);cg_b(35);cg_b(51);cg_b(50);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(103);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(50);a64_nl();
    cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(98);cg_b(97);cg_b(100);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    // rt_str_open / rt_b48 / rt_b49
    cg_b(114);cg_b(116);cg_b(95);cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(111);cg_b(112);cg_b(101);cg_b(110);cg_b(58);a64_nl();
    cg_b(115);cg_b(116);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);cg_b(54);cg_b(93);cg_b(33);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(115);cg_b(112);a64_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(52);cg_b(48);cg_b(57);cg_b(54);a64_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(56);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(101);cg_b(32);cg_b(46);cg_b(115);cg_b(111);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(52);cg_b(48);cg_b(57);cg_b(53);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(103);cg_b(116);cg_b(32);cg_b(46);cg_b(115);cg_b(111);cg_b(95);cg_b(101);cg_b(114);cg_b(114);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(49);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(48);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(46);cg_b(115);cg_b(111);cg_b(95);cg_b(99);cg_b(112);cg_b(58);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(49);cg_b(51);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(49);cg_b(49);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(50);cg_b(93);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(49);cg_b(51);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(50);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(32);cg_b(120);cg_b(49);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(49);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(49);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(57);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(115);cg_b(111);cg_b(95);cg_b(99);cg_b(112);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(98);cg_b(32);cg_b(119);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(120);cg_b(57);cg_b(93);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(51);cg_b(44);cg_b(32);cg_b(120);cg_b(50);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(120);cg_b(49);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(115);cg_b(112);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);cg_b(48);cg_b(48);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(56);cg_b(44);cg_b(32);cg_b(35);cg_b(53);cg_b(54);a64_nl();
    cg_b(115);cg_b(118);cg_b(99);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(120);cg_b(50);cg_b(57);a64_nl();
    cg_b(108);cg_b(100);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(46);cg_b(115);cg_b(111);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_b(58);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(120);cg_b(50);cg_b(57);a64_nl();
    cg_b(108);cg_b(100);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(56);cg_b(58);a64_nl();
    cg_b(115);cg_b(116);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);cg_b(54);cg_b(93);cg_b(33);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(108);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(111);cg_b(112);cg_b(101);cg_b(110);a64_nl();
    cg_b(108);cg_b(100);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(93);a64_nl();
    cg_b(46);cg_b(102);cg_b(111);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(57);cg_b(58);a64_nl();
    cg_b(115);cg_b(116);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);cg_b(54);cg_b(93);cg_b(33);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(44);cg_b(32);cg_b(35);cg_b(53);cg_b(55);cg_b(55);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(50);cg_b(44);cg_b(32);cg_b(35);cg_b(52);cg_b(50);cg_b(48);a64_nl();
    cg_b(98);cg_b(108);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(111);cg_b(112);cg_b(101);cg_b(110);a64_nl();
    cg_b(108);cg_b(100);cg_b(112);cg_b(32);cg_b(120);cg_b(50);cg_b(57);cg_b(44);cg_b(32);cg_b(120);cg_b(51);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(115);cg_b(112);cg_b(93);cg_b(44);cg_b(32);cg_b(35);cg_b(49);cg_b(54);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(108);cg_b(116);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);a64_nl();
    cg_b(108);cg_b(100);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(120);cg_b(48);a64_nl();
    cg_b(98);cg_b(46);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);a64_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(35);cg_b(45);cg_b(49);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(93);a64_nl();
    cg_b(97);cg_b(100);cg_b(114);cg_b(112);cg_b(32);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);a64_nl();
    cg_b(115);cg_b(116);cg_b(114);cg_b(32);cg_b(120);cg_b(122);cg_b(114);cg_b(44);cg_b(32);cg_b(91);cg_b(120);cg_b(57);cg_b(44);cg_b(32);cg_b(58);cg_b(108);cg_b(111);cg_b(49);cg_b(50);cg_b(58);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(93);a64_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);a64_nl();
    cg_b(114);cg_b(101);cg_b(116);a64_nl();
    return;
}

function codegen_arm64_run(): i64 {
    // Hard gate: never emit assembly unless Verdict approved
    if (g_state[24] != 1) {
        return 5;
    }

    g_state[25] = 0;
    a64_emit_text_header();

    var fid: i64 = 0;
    var fcnt: i64 = g_state[9];
    while (fid < fcnt) {
        a64_emit_func_ir(fid);
        fid = fid + 1;
    }

    a64_emit_rt_helpers();
    a64_emit_rodata();
    a64_emit_bss();
    return 0;
}
