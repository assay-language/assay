// Assay v0.2 Self-Hosted Compiler — Stage 18a: AT&T x86_64 Codegen (Zero libc)
// Hard gate: emits nothing unless g_state[24] (verdict_ok) == 1.

function cg_b(c: u8): void { asm_emit_byte(c); return; }
function cg_nl(): void { asm_emit_byte(10); return; }
function cg_sp(): void { asm_emit_byte(32); return; }
function cg_cm(): void { asm_emit_byte(44); asm_emit_byte(32); return; }
function cg_int(n: i64): void { asm_emit_i64(n); return; }

function cg_rax(): void { cg_b(37); cg_b(114); cg_b(97); cg_b(120); return; }
function cg_rcx(): void { cg_b(37); cg_b(114); cg_b(99); cg_b(120); return; }
function cg_rdx(): void { cg_b(37); cg_b(114); cg_b(100); cg_b(120); return; }
function cg_rdi(): void { cg_b(37); cg_b(114); cg_b(100); cg_b(105); return; }
function cg_rsi(): void { cg_b(37); cg_b(114); cg_b(115); cg_b(105); return; }
function cg_rbp(): void { cg_b(37); cg_b(114); cg_b(98); cg_b(112); return; }
function cg_rsp(): void { cg_b(37); cg_b(114); cg_b(115); cg_b(112); return; }

function cg_arg_reg(i: i64): void {
    if (i == 0) { cg_rdi(); return; }
    if (i == 1) { cg_rsi(); return; }
    if (i == 2) { cg_rdx(); return; }
    if (i == 3) { cg_rcx(); return; }
    cg_b(37); cg_b(114);
    if (i == 4) { cg_b(56); } else { cg_b(57); }
    return;
}

function cg_slot_mem(slot: i64): void {
    cg_b(45);
    cg_int((slot + 1) * 8);
    cg_b(40); cg_rbp(); cg_b(41);
    return;
}

function cg_movq(): void {
    cg_b(109); cg_b(111); cg_b(118); cg_b(113); cg_sp();
    return;
}

function cg_load_rax(slot: i64): void {
    cg_movq(); cg_slot_mem(slot); cg_cm(); cg_rax(); cg_nl();
    return;
}

function cg_load_rcx(slot: i64): void {
    cg_movq(); cg_slot_mem(slot); cg_cm(); cg_rcx(); cg_nl();
    return;
}

function cg_store_rax(slot: i64): void {
    cg_movq(); cg_rax(); cg_cm(); cg_slot_mem(slot); cg_nl();
    return;
}

function cg_mov_imm_rax(imm: i64): void {
    cg_movq(); cg_b(36); cg_int(imm); cg_cm(); cg_rax(); cg_nl();
    return;
}

function cg_call_lbl(prefix: u8, id: i64): void {
    cg_b(99); cg_b(97); cg_b(108); cg_b(108); cg_sp();
    cg_b(prefix); cg_int(id); cg_nl();
    return;
}

function cg_jmp_local(fid: i64, lbl: i64): void {
    cg_b(106); cg_b(109); cg_b(112); cg_sp();
    cg_b(46); cg_b(76); cg_int(fid); cg_b(95); cg_int(lbl); cg_nl();
    return;
}

function cg_emit_text_header(): void {
    // .text\n.globl _start\n
    cg_b(46); cg_b(116); cg_b(101); cg_b(120); cg_b(116); cg_nl();
    cg_b(46); cg_b(103); cg_b(108); cg_b(111); cg_b(98); cg_b(108); cg_sp();
    cg_b(95); cg_b(115); cg_b(116); cg_b(97); cg_b(114); cg_b(116); cg_nl();
    // _start:\n
    cg_b(95); cg_b(115); cg_b(116); cg_b(97); cg_b(114); cg_b(116); cg_b(58); cg_nl();
    // movq 0(%rsp), %rax; movq %rax, rt_argc(%rip)
    cg_movq(); cg_b(48); cg_b(40); cg_rsp(); cg_b(41); cg_cm(); cg_rax(); cg_nl();
    cg_movq(); cg_rax(); cg_cm();
    cg_b(114); cg_b(116); cg_b(95); cg_b(97); cg_b(114); cg_b(103); cg_b(99);
    cg_b(40); cg_b(37); cg_b(114); cg_b(105); cg_b(112); cg_b(41); cg_nl();
    // leaq 8(%rsp), %rax; movq %rax, rt_argv(%rip)
    cg_b(108); cg_b(101); cg_b(97); cg_b(113); cg_sp();
    cg_b(56); cg_b(40); cg_rsp(); cg_b(41); cg_cm(); cg_rax(); cg_nl();
    cg_movq(); cg_rax(); cg_cm();
    cg_b(114); cg_b(116); cg_b(95); cg_b(97); cg_b(114); cg_b(103); cg_b(118);
    cg_b(40); cg_b(37); cg_b(114); cg_b(105); cg_b(112); cg_b(41); cg_nl();
    // Initialize buffered I/O fds to -1
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    // call f<main_id>
    cg_call_lbl(102, g_state[10]);
    // Flush buffered write stream before exit (preserve main return code)
    cg_b(112);cg_b(117);cg_b(115);cg_b(104);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(113);cg_b(32);cg_b(36);cg_b(56);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_nl();
    cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(108);cg_b(117);cg_b(115);cg_b(104);cg_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(113);cg_b(32);cg_b(36);cg_b(56);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_nl();
    cg_b(112);cg_b(111);cg_b(112);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    // movq $60, %rax; syscall
    cg_mov_imm_rax(60);
    cg_b(115); cg_b(121); cg_b(115); cg_b(99); cg_b(97); cg_b(108); cg_b(108); cg_nl();
    return;
}

function cg_emit_mnemonic_op(op: i64): void {
    // Emit binary op between %rcx (rhs) and %rax (lhs), result in %rax
    if (op == 6) {
        cg_b(97); cg_b(100); cg_b(100); cg_b(113); cg_sp(); cg_rcx(); cg_cm(); cg_rax(); cg_nl();
        return;
    }
    if (op == 7) {
        cg_b(115); cg_b(117); cg_b(98); cg_b(113); cg_sp(); cg_rcx(); cg_cm(); cg_rax(); cg_nl();
        return;
    }
    if (op == 8) {
        cg_b(105); cg_b(109); cg_b(117); cg_b(108); cg_b(113); cg_sp(); cg_rcx(); cg_cm(); cg_rax(); cg_nl();
        return;
    }
    if (op == 9 || op == 10) {
        // cqo; idivq %rcx
        cg_b(99); cg_b(113); cg_b(111); cg_nl();
        cg_b(105); cg_b(100); cg_b(105); cg_b(118); cg_b(113); cg_sp(); cg_rcx(); cg_nl();
        if (op == 10) { cg_movq(); cg_rdx(); cg_cm(); cg_rax(); cg_nl(); }
        return;
    }
    if (op == 25) {
        cg_b(97); cg_b(110); cg_b(100); cg_b(113); cg_sp(); cg_rcx(); cg_cm(); cg_rax(); cg_nl();
        return;
    }
    if (op == 26) {
        cg_b(111); cg_b(114); cg_b(113); cg_sp(); cg_rcx(); cg_cm(); cg_rax(); cg_nl();
        return;
    }
    if (op == 27) {
        cg_b(120); cg_b(111); cg_b(114); cg_b(113); cg_sp(); cg_rcx(); cg_cm(); cg_rax(); cg_nl();
        return;
    }
    if (op == 29) {
        // shlq %cl, %rax
        cg_b(115); cg_b(104); cg_b(108); cg_b(113); cg_sp();
        cg_b(37); cg_b(99); cg_b(108); cg_cm(); cg_rax(); cg_nl();
        return;
    }
    if (op == 30) {
        // shrq %cl, %rax (logical right shift)
        cg_b(115); cg_b(104); cg_b(114); cg_b(113); cg_sp();
        cg_b(37); cg_b(99); cg_b(108); cg_cm(); cg_rax(); cg_nl();
        return;
    }
    // Comparisons: cmpq %rcx, %rax; setXX %al; movzbq %al, %rax
    cg_b(99); cg_b(109); cg_b(112); cg_b(113); cg_sp(); cg_rcx(); cg_cm(); cg_rax(); cg_nl();
    cg_b(115); cg_b(101); cg_b(116);
    if (op == 12) { cg_b(101); }
    if (op == 13) { cg_b(110); cg_b(101); }
    if (op == 14) { cg_b(108); }
    if (op == 15) { cg_b(108); cg_b(101); }
    if (op == 16) { cg_b(103); }
    if (op == 17) { cg_b(103); cg_b(101); }
    cg_sp(); cg_b(37); cg_b(97); cg_b(108); cg_nl();
    cg_b(109); cg_b(111); cg_b(118); cg_b(122); cg_b(98); cg_b(113); cg_sp();
    cg_b(37); cg_b(97); cg_b(108); cg_cm(); cg_rax(); cg_nl();
    return;
}

function cg_emit_oob_check(len: i64): void {
    // cmpq $<len>, %rcx; jae rt_oob
    cg_b(99); cg_b(109); cg_b(112); cg_b(113); cg_sp();
    cg_b(36); cg_int(len); cg_cm(); cg_rcx(); cg_nl();
    cg_b(106); cg_b(97); cg_b(101); cg_sp();
    cg_b(114); cg_b(116); cg_b(95); cg_b(111); cg_b(111); cg_b(98); cg_nl();
    return;
}

function cg_emit_func_ir(fid: i64): void {
    var fb: i64 = fid * 8;
    var pcnt: i64 = func_get(fb + 2);
    var fbytes: i64 = func_get(fb + 4);
    var start: i64 = func_get(fb + 5);
    var cnt: i64 = func_get(fb + 6);
    var end: i64 = start + cnt;

    // f<fid>:\n pushq %rbp; movq %rsp, %rbp; subq $<fbytes>, %rsp
    cg_b(102); cg_int(fid); cg_b(58); cg_nl();
    cg_b(112); cg_b(117); cg_b(115); cg_b(104); cg_b(113); cg_sp(); cg_rbp(); cg_nl();
    cg_movq(); cg_rsp(); cg_cm(); cg_rbp(); cg_nl();
    if (fbytes > 0) {
        cg_b(115); cg_b(117); cg_b(98); cg_b(113); cg_sp();
        cg_b(36); cg_int(fbytes); cg_cm(); cg_rsp(); cg_nl();
    }
    var pi: i64 = 0;
    while (pi < pcnt) {
        cg_movq(); cg_arg_reg(pi); cg_cm(); cg_slot_mem(pi); cg_nl();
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
            // .L<fid>_<dst>:
            cg_b(46); cg_b(76); cg_int(fid); cg_b(95); cg_int(dst); cg_b(58); cg_nl();
        }
        if (op == 4) {
            cg_mov_imm_rax(imm);
            cg_store_rax(dst);
        }
        if (op == 5) {
            cg_load_rax(s1);
            cg_store_rax(dst);
        }
        if ((op >= 6 && op <= 10) || (op >= 12 && op <= 17) || (op >= 25 && op <= 27) || op == 29 || op == 30) {
            cg_load_rax(s1);
            cg_load_rcx(s2);
            cg_emit_mnemonic_op(op);
            cg_store_rax(dst);
        }
        if (op == 11) {
            cg_load_rax(s1);
            cg_b(110); cg_b(101); cg_b(103); cg_b(113); cg_sp(); cg_rax(); cg_nl();
            cg_store_rax(dst);
        }
        if (op == 18) {
            cg_load_rax(s1);
            cg_b(120); cg_b(111); cg_b(114); cg_b(113); cg_sp(); cg_b(36); cg_b(49); cg_cm(); cg_rax(); cg_nl();
            cg_store_rax(dst);
        }
        if (op == 28) {
            cg_load_rax(s1);
            cg_b(110); cg_b(111); cg_b(116); cg_b(113); cg_sp(); cg_rax(); cg_nl();
            if (ty == 2) {
                // andq $255, %rax
                cg_b(97); cg_b(110); cg_b(100); cg_b(113); cg_sp();
                cg_b(36); cg_int(255); cg_cm(); cg_rax(); cg_nl();
            }
            cg_store_rax(dst);
        }
        if (op == 19) {
            cg_jmp_local(fid, dst);
        }
        if (op == 20) {
            cg_load_rax(s1);
            cg_b(116); cg_b(101); cg_b(115); cg_b(116); cg_b(113); cg_sp(); cg_rax(); cg_cm(); cg_rax(); cg_nl();
            cg_b(106); cg_b(122); cg_sp();
            cg_b(46); cg_b(76); cg_int(fid); cg_b(95); cg_int(dst); cg_nl();
        }
        if (op == 21) {
            if (arg_sp >= 0 && arg_sp < 64) { arg_stk[arg_sp] = s1; arg_sp = arg_sp + 1; }
        }
        if (op == 22) {
            var base_sp: i64 = arg_sp - s2;
            if (base_sp < 0) { base_sp = 0; }
            var ai: i64 = 0;
            while (ai < s2 && ai < 6) {
                cg_load_rax(arg_stk[base_sp + ai]);
                cg_movq(); cg_rax(); cg_cm(); cg_arg_reg(ai); cg_nl();
                ai = ai + 1;
            }
            arg_sp = base_sp;
            cg_call_lbl(102, s1);
            if (dst >= 0) { cg_store_rax(dst); }
        }
        if (op == 23) {
            if (s1 >= 0) { cg_load_rax(s1); }
            cg_b(106); cg_b(109); cg_b(112); cg_sp();
            cg_b(46); cg_b(69); cg_int(fid); cg_nl();
        }
        if (op == 24) {
            cg_load_rax(s1);
            cg_movq(); cg_rax(); cg_cm(); cg_rdi(); cg_nl();
            cg_b(99); cg_b(97); cg_b(108); cg_b(108); cg_sp();
            cg_b(114); cg_b(116); cg_b(95); cg_b(119); cg_b(105); cg_nl();
        }
        if (op == 31 || op == 33) {
            // OP_ARR_INIT / OP_ARR_STORE: base=dst, idx=s1, val=s2, len=imm
            cg_load_rcx(s1);
            cg_emit_oob_check(imm);
            cg_b(110); cg_b(101); cg_b(103); cg_b(113); cg_sp(); cg_rcx(); cg_nl();
            cg_load_rax(s2);
            // movq %rax, -<(dst+1)*8>(%rbp, %rcx, 8)
            cg_movq(); cg_rax(); cg_cm();
            cg_b(45); cg_int((dst + 1) * 8);
            cg_b(40); cg_rbp(); cg_cm(); cg_rcx(); cg_cm(); cg_b(56); cg_b(41); cg_nl();
        }
        if (op == 32) {
            // OP_ARR_LOAD: dst=res, idx=s1, base=s2, len=imm
            cg_load_rcx(s1);
            cg_emit_oob_check(imm);
            cg_b(110); cg_b(101); cg_b(103); cg_b(113); cg_sp(); cg_rcx(); cg_nl();
            cg_movq();
            cg_b(45); cg_int((s2 + 1) * 8);
            cg_b(40); cg_rbp(); cg_cm(); cg_rcx(); cg_cm(); cg_b(56); cg_b(41);
            cg_cm(); cg_rax(); cg_nl();
            cg_store_rax(dst);
        }
        if (op == 34) {
            // OP_SARR_LOAD: dst=res, idx=s1, sarr=s2, len=imm
            cg_load_rcx(s1);
            cg_emit_oob_check(imm);
            cg_b(108); cg_b(101); cg_b(97); cg_b(113); cg_sp();
            cg_b(115); cg_int(s2);
            cg_b(40); cg_b(37); cg_b(114); cg_b(105); cg_b(112); cg_b(41); cg_cm(); cg_rax(); cg_nl();
            if (ty == 2) {
                // movzbq (%rax,%rcx,1), %rax
                cg_b(109); cg_b(111); cg_b(118); cg_b(122); cg_b(98); cg_b(113); cg_sp();
                cg_b(40); cg_rax(); cg_cm(); cg_rcx(); cg_cm(); cg_b(49); cg_b(41); cg_cm(); cg_rax(); cg_nl();
            } else {
                cg_movq();
                cg_b(40); cg_rax(); cg_cm(); cg_rcx(); cg_cm(); cg_b(56); cg_b(41); cg_cm(); cg_rax(); cg_nl();
            }
            cg_store_rax(dst);
        }
        if (op == 35) {
            // OP_SARR_STORE: sarr=dst, idx=s1, val=s2, len=imm
            cg_load_rcx(s1);
            cg_emit_oob_check(imm);
            cg_b(108); cg_b(101); cg_b(97); cg_b(113); cg_sp();
            cg_b(115); cg_int(dst);
            cg_b(40); cg_b(37); cg_b(114); cg_b(105); cg_b(112); cg_b(41); cg_cm(); cg_rdx(); cg_nl();
            cg_load_rax(s2);
            if (ty == 2) {
                cg_b(109); cg_b(111); cg_b(118); cg_b(98); cg_sp();
                cg_b(37); cg_b(97); cg_b(108); cg_cm();
                cg_b(40); cg_rdx(); cg_cm(); cg_rcx(); cg_cm(); cg_b(49); cg_b(41); cg_nl();
            } else {
                cg_movq(); cg_rax(); cg_cm();
                cg_b(40); cg_rdx(); cg_cm(); cg_rcx(); cg_cm(); cg_b(56); cg_b(41); cg_nl();
            }
        }
        if ((op >= 36 && op <= 46) || (op >= 48 && op <= 56)) {
            var bbase: i64 = arg_sp - s1;
            if (bbase < 0) { bbase = 0; }
            var bi: i64 = 0;
            while (bi < s1 && bi < 6) {
                cg_load_rax(arg_stk[bbase + bi]);
                cg_movq(); cg_rax(); cg_cm(); cg_arg_reg(bi); cg_nl();
                bi = bi + 1;
            }
            arg_sp = bbase;
            // call rt_b<op>
            cg_b(99); cg_b(97); cg_b(108); cg_b(108); cg_sp();
            cg_b(114); cg_b(116); cg_b(95); cg_b(98); cg_int(op); cg_nl();
            if (dst >= 0) { cg_store_rax(dst); }
        }
        if (op == 47) {
            // OP_STR_CONST: leaq str_d<imm>(%rip), %rax; movq %rax, slot(dst)
            cg_b(108);cg_b(101);cg_b(97);cg_b(113);cg_b(32);cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(100);
            cg_int(imm);
            cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);
            cg_nl();
            cg_store_rax(dst);
        }
        i = i + 1;
    }

    // .E<fid>:\n movq %rbp, %rsp; popq %rbp; ret
    cg_b(46); cg_b(69); cg_int(fid); cg_b(58); cg_nl();
    cg_movq(); cg_rbp(); cg_cm(); cg_rsp(); cg_nl();
    cg_b(112); cg_b(111); cg_b(112); cg_b(113); cg_sp(); cg_rbp(); cg_nl();
    cg_b(114); cg_b(101); cg_b(116); cg_nl();
    return;
}

function cg_emit_rt_helpers(): void {
    // rt_oob: exit(134)
    cg_b(114); cg_b(116); cg_b(95); cg_b(111); cg_b(111); cg_b(98); cg_b(58); cg_nl();
    cg_movq(); cg_b(36); cg_int(134); cg_cm(); cg_rdi(); cg_nl();
    cg_mov_imm_rax(60);
    cg_b(115); cg_b(121); cg_b(115); cg_b(99); cg_b(97); cg_b(108); cg_b(108); cg_nl();

    // rt_b44: write_byte(u8) -> sys_write(1, &b, 1)
    cg_b(114); cg_b(116); cg_b(95); cg_b(98); cg_int(44); cg_b(58); cg_nl();
    cg_b(112); cg_b(117); cg_b(115); cg_b(104); cg_b(113); cg_sp(); cg_rdi(); cg_nl();
    cg_movq(); cg_rsp(); cg_cm(); cg_rsi(); cg_nl();
    cg_movq(); cg_b(36); cg_b(49); cg_cm(); cg_rdi(); cg_nl();
    cg_movq(); cg_b(36); cg_b(49); cg_cm(); cg_rdx(); cg_nl();
    cg_mov_imm_rax(1);
    cg_b(115); cg_b(121); cg_b(115); cg_b(99); cg_b(97); cg_b(108); cg_b(108); cg_nl();
    cg_b(112); cg_b(111); cg_b(112); cg_b(113); cg_sp(); cg_rdi(); cg_nl();
    cg_b(114); cg_b(101); cg_b(116); cg_nl();

    // rt_b36: arg_count() -> rt_argc
    cg_b(114); cg_b(116); cg_b(95); cg_b(98); cg_int(36); cg_b(58); cg_nl();
    cg_movq();
    cg_b(114); cg_b(116); cg_b(95); cg_b(97); cg_b(114); cg_b(103); cg_b(99);
    cg_b(40); cg_b(37); cg_b(114); cg_b(105); cg_b(112); cg_b(41); cg_cm(); cg_rax(); cg_nl();
    cg_b(114); cg_b(101); cg_b(116); cg_nl();

    // rt_wflush: flush 64 KB buffered write stream
    cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(108);cg_b(117);cg_b(115);cg_b(104);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_nl();
    cg_b(106);cg_b(108);cg_b(101);cg_b(32);cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(111);cg_b(107);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_nl();
    cg_b(108);cg_b(101);cg_b(97);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(98);cg_b(117);cg_b(102);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(108);cg_b(111);cg_b(111);cg_b(112);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(49);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(115);cg_b(121);cg_b(115);cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(105);cg_b(111);cg_b(101);cg_b(114);cg_b(114);cg_nl();
    cg_b(106);cg_b(122);cg_b(32);cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_nl();
    cg_b(106);cg_b(103);cg_b(32);cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(108);cg_b(111);cg_b(111);cg_b(112);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(111);cg_b(107);cg_b(58);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(105);cg_b(111);cg_b(101);cg_b(114);cg_b(114);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(46);cg_b(119);cg_b(102);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b43: file_close(fd) -> flush/invalidate buffers + sys_close(3)
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(51);cg_b(58);cg_nl();
    // Guard: reject fd < 0 without touching active buffers
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(98);cg_b(97);cg_b(100);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(99);cg_b(104);cg_b(107);cg_b(95);cg_b(114);cg_nl();
    cg_b(112);cg_b(117);cg_b(115);cg_b(104);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(108);cg_b(117);cg_b(115);cg_b(104);cg_nl();
    cg_b(112);cg_b(111);cg_b(112);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(99);cg_b(104);cg_b(107);cg_b(95);cg_b(114);cg_b(58);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(115);cg_b(121);cg_b(115);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(115);cg_b(121);cg_b(115);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(51);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(115);cg_b(121);cg_b(115);cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_nl();
    cg_b(106);cg_b(110);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(46);cg_b(102);cg_b(99);cg_b(95);cg_b(98);cg_b(97);cg_b(100);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();

    // rt_b37..rt_b42 + full signed 64-bit rt_wi
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(51);cg_b(55);cg_b(58);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(97);cg_b(108);cg_b(49);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(103);cg_b(101);cg_b(32);cg_b(46);cg_b(97);cg_b(108);cg_b(49);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(56);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(46);cg_b(97);cg_b(108);cg_b(48);cg_b(58);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(98);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(40);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(49);cg_b(41);cg_nl();
    cg_b(106);cg_b(101);cg_b(32);cg_b(46);cg_b(97);cg_b(108);cg_b(50);cg_nl();
    cg_b(105);cg_b(110);cg_b(99);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(109);cg_b(112);cg_b(32);cg_b(46);cg_b(97);cg_b(108);cg_b(48);cg_nl();
    cg_b(46);cg_b(97);cg_b(108);cg_b(49);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(46);cg_b(97);cg_b(108);cg_b(50);cg_b(58);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(51);cg_b(56);cg_b(58);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(49);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(103);cg_b(101);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(49);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_b(44);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(49);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(56);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(46);cg_b(97);cg_b(98);cg_b(48);cg_b(58);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(98);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(49);cg_b(41);cg_nl();
    cg_b(106);cg_b(101);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(49);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_b(44);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(106);cg_b(101);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(50);cg_nl();
    cg_b(105);cg_b(110);cg_b(99);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(106);cg_b(109);cg_b(112);cg_b(32);cg_b(46);cg_b(97);cg_b(98);cg_b(48);cg_nl();
    cg_b(46);cg_b(97);cg_b(98);cg_b(50);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(122);cg_b(98);cg_b(113);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(49);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(46);cg_b(97);cg_b(98);cg_b(49);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(51);cg_b(57);cg_b(58);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(103);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(56);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(108);cg_b(32);cg_b(37);cg_b(101);cg_b(115);cg_b(105);cg_b(44);cg_b(37);cg_b(101);cg_b(115);cg_b(105);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(108);cg_b(32);cg_b(37);cg_b(101);cg_b(100);cg_b(120);cg_b(44);cg_b(37);cg_b(101);cg_b(100);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(108);cg_b(32);cg_b(36);cg_b(50);cg_b(44);cg_b(37);cg_b(101);cg_b(97);cg_b(120);cg_nl();
    cg_b(115);cg_b(121);cg_b(115);cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(46);cg_b(102);cg_b(111);cg_b(49);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(48);cg_b(58);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(99);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(103);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(97);cg_b(114);cg_b(103);cg_b(118);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(56);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(108);cg_b(32);cg_b(36);cg_b(53);cg_b(55);cg_b(55);cg_b(44);cg_b(37);cg_b(101);cg_b(115);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(108);cg_b(32);cg_b(36);cg_b(52);cg_b(50);cg_b(48);cg_b(44);cg_b(37);cg_b(101);cg_b(100);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(108);cg_b(32);cg_b(36);cg_b(50);cg_b(44);cg_b(37);cg_b(101);cg_b(97);cg_b(120);cg_nl();
    cg_b(115);cg_b(121);cg_b(115);cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(49);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b41: file_read(fd) -> 64 KB buffered sys_read
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(49);cg_b(58);cg_nl();
    // Guard: reject fd < 0 without touching active read buffer
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(98);cg_b(97);cg_b(100);cg_b(102);cg_b(100);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(114);cg_b(101);cg_b(102);cg_b(105);cg_b(108);cg_b(108);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(106);cg_b(108);cg_b(32);cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(98);cg_b(121);cg_b(116);cg_b(101);cg_nl();
    cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(114);cg_b(101);cg_b(102);cg_b(105);cg_b(108);cg_b(108);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(108);cg_b(101);cg_b(97);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(98);cg_b(117);cg_b(102);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(54);cg_b(53);cg_b(53);cg_b(51);cg_b(54);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(108);cg_b(32);cg_b(37);cg_b(101);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(101);cg_b(97);cg_b(120);cg_nl();
    cg_b(115);cg_b(121);cg_b(115);cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(108);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(101);cg_b(111);cg_b(102);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(98);cg_b(121);cg_b(116);cg_b(101);cg_b(58);cg_nl();
    cg_b(108);cg_b(101);cg_b(97);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(98);cg_b(117);cg_b(102);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(122);cg_b(98);cg_b(113);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(49);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(105);cg_b(110);cg_b(99);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(101);cg_b(111);cg_b(102);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(46);cg_b(102);cg_b(114);cg_b(95);cg_b(98);cg_b(97);cg_b(100);cg_b(102);cg_b(100);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b42: file_write(fd, b) -> 64 KB buffered sys_write
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(50);cg_b(58);cg_nl();
    // Guard: reject fd < 0 without touching active write buffer
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(98);cg_b(97);cg_b(100);cg_b(102);cg_b(100);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(106);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(115);cg_b(119);cg_b(105);cg_b(116);cg_b(99);cg_b(104);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(36);cg_b(54);cg_b(53);cg_b(53);cg_b(51);cg_b(54);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(106);cg_b(108);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(102);cg_b(97);cg_b(115);cg_b(116);cg_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(115);cg_b(119);cg_b(105);cg_b(116);cg_b(99);cg_b(104);cg_b(58);cg_nl();
    cg_b(112);cg_b(117);cg_b(115);cg_b(104);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(112);cg_b(117);cg_b(115);cg_b(104);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(113);cg_b(32);cg_b(36);cg_b(56);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_nl();
    cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(108);cg_b(117);cg_b(115);cg_b(104);cg_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(113);cg_b(32);cg_b(36);cg_b(56);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_nl();
    cg_b(112);cg_b(111);cg_b(112);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(112);cg_b(111);cg_b(112);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(102);cg_b(97);cg_b(115);cg_b(116);cg_b(58);cg_nl();
    cg_b(108);cg_b(101);cg_b(97);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(98);cg_b(117);cg_b(102);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(98);cg_b(32);cg_b(37);cg_b(115);cg_b(105);cg_b(108);cg_b(44);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(49);cg_b(41);cg_nl();
    cg_b(105);cg_b(110);cg_b(99);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(49);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(46);cg_b(102);cg_b(119);cg_b(95);cg_b(98);cg_b(97);cg_b(100);cg_b(102);cg_b(100);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(105);cg_b(58);cg_nl();
    cg_b(112);cg_b(117);cg_b(115);cg_b(104);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_b(44);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(113);cg_b(32);cg_b(36);cg_b(51);cg_b(50);cg_b(44);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(108);cg_b(101);cg_b(97);cg_b(113);cg_b(32);cg_b(45);cg_b(49);cg_b(40);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(98);cg_b(32);cg_b(36);cg_b(49);cg_b(48);cg_b(44);cg_b(40);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(49);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_b(44);cg_b(37);cg_b(114);cg_b(56);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(110);cg_b(115);cg_b(32);cg_b(46);cg_b(119);cg_b(105);cg_b(48);cg_nl();
    cg_b(110);cg_b(101);cg_b(103);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(49);cg_b(44);cg_b(37);cg_b(114);cg_b(56);cg_nl();
    cg_b(46);cg_b(119);cg_b(105);cg_b(48);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(49);cg_b(48);cg_b(44);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(46);cg_b(119);cg_b(105);cg_b(49);cg_b(58);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_nl();
    cg_b(100);cg_b(105);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(97);cg_b(100);cg_b(100);cg_b(98);cg_b(32);cg_b(36);cg_b(52);cg_b(56);cg_b(44);cg_b(37);cg_b(100);cg_b(108);cg_nl();
    cg_b(100);cg_b(101);cg_b(99);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(98);cg_b(32);cg_b(37);cg_b(100);cg_b(108);cg_b(44);cg_b(40);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_b(41);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(119);cg_b(105);cg_b(49);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_b(44);cg_b(37);cg_b(114);cg_b(56);cg_nl();
    cg_b(106);cg_b(122);cg_b(32);cg_b(46);cg_b(119);cg_b(105);cg_b(50);cg_nl();
    cg_b(100);cg_b(101);cg_b(99);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(98);cg_b(32);cg_b(36);cg_b(52);cg_b(53);cg_b(44);cg_b(40);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_b(41);cg_nl();
    cg_b(46);cg_b(119);cg_b(105);cg_b(50);cg_b(58);cg_nl();
    cg_b(108);cg_b(101);cg_b(97);cg_b(113);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_b(41);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(49);cg_b(44);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(49);cg_b(44);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(115);cg_b(121);cg_b(115);cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_b(44);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_nl();
    cg_b(112);cg_b(111);cg_b(112);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b45: str_len(s) -> O(1) len load
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(53);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(56);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b46: str_byte(s, i) -> bounds-checked u8 load
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(54);cg_b(58);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(56);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(106);cg_b(97);cg_b(101);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(111);cg_b(111);cg_b(98);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(48);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(122);cg_b(98);cg_b(113);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_b(44);cg_b(49);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_str_open(rdi = str_desc*, esi = flags, edx = mode) -> rax = fd or -1
    cg_b(114);cg_b(116);cg_b(95);cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(111);cg_b(112);cg_b(101);cg_b(110);cg_b(58);cg_nl();
    cg_b(112);cg_b(117);cg_b(115);cg_b(104);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_nl();
    cg_b(115);cg_b(117);cg_b(98);cg_b(113);cg_b(32);cg_b(36);cg_b(52);cg_b(49);cg_b(49);cg_b(50);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(56);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(106);cg_b(108);cg_b(101);cg_b(32);cg_b(46);cg_b(115);cg_b(111);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(36);cg_b(52);cg_b(48);cg_b(57);cg_b(53);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_nl();
    cg_b(106);cg_b(103);cg_b(32);cg_b(46);cg_b(115);cg_b(111);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(48);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(57);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(49);cg_b(48);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(49);cg_b(48);cg_nl();
    cg_b(46);cg_b(115);cg_b(111);cg_b(95);cg_b(99);cg_b(112);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(98);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(56);cg_b(44);cg_b(37);cg_b(114);cg_b(49);cg_b(48);cg_b(44);cg_b(49);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(97);cg_b(108);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(98);cg_b(32);cg_b(37);cg_b(97);cg_b(108);cg_b(44);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(57);cg_b(44);cg_b(37);cg_b(114);cg_b(49);cg_b(48);cg_b(44);cg_b(49);cg_b(41);cg_nl();
    cg_b(105);cg_b(110);cg_b(99);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(49);cg_b(48);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(49);cg_b(48);cg_nl();
    cg_b(106);cg_b(108);cg_b(32);cg_b(46);cg_b(115);cg_b(111);cg_b(95);cg_b(99);cg_b(112);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(98);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(57);cg_b(44);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(49);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(57);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(108);cg_b(32);cg_b(36);cg_b(50);cg_b(44);cg_b(32);cg_b(37);cg_b(101);cg_b(97);cg_b(120);cg_nl();
    cg_b(115);cg_b(121);cg_b(115);cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_nl();
    cg_b(112);cg_b(111);cg_b(112);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(46);cg_b(115);cg_b(111);cg_b(95);cg_b(101);cg_b(114);cg_b(114);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(112);cg_nl();
    cg_b(112);cg_b(111);cg_b(112);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(98);cg_b(112);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b48: file_open_read_str(path: str) -> fd
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(56);cg_b(58);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(108);cg_b(32);cg_b(37);cg_b(101);cg_b(115);cg_b(105);cg_b(44);cg_b(32);cg_b(37);cg_b(101);cg_b(115);cg_b(105);cg_nl();
    cg_b(120);cg_b(111);cg_b(114);cg_b(108);cg_b(32);cg_b(37);cg_b(101);cg_b(100);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(101);cg_b(100);cg_b(120);cg_nl();
    cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(111);cg_b(112);cg_b(101);cg_b(110);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(98);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(98);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(46);cg_b(102);cg_b(111);cg_b(98);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b49: file_open_write_str(path: str) -> fd
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(52);cg_b(57);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(108);cg_b(32);cg_b(36);cg_b(53);cg_b(55);cg_b(55);cg_b(44);cg_b(32);cg_b(37);cg_b(101);cg_b(115);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(108);cg_b(32);cg_b(36);cg_b(52);cg_b(50);cg_b(48);cg_b(44);cg_b(32);cg_b(37);cg_b(101);cg_b(100);cg_b(120);cg_nl();
    cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(111);cg_b(112);cg_b(101);cg_b(110);cg_nl();
    cg_b(116);cg_b(101);cg_b(115);cg_b(116);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(115);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(119);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(99);cg_b(109);cg_b(112);cg_b(113);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(106);cg_b(110);cg_b(101);cg_b(32);cg_b(46);cg_b(102);cg_b(111);cg_b(119);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(45);cg_b(49);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(36);cg_b(48);cg_b(44);cg_b(32);cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(40);cg_b(37);cg_b(114);cg_b(105);cg_b(112);cg_b(41);cg_nl();
    cg_b(46);cg_b(102);cg_b(111);cg_b(119);cg_b(115);cg_b(95);cg_b(114);cg_b(101);cg_b(116);cg_b(58);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b50: mmap(addr, len, prot, flags, fd, off) -> rax
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(48);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(49);cg_b(48);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(108);cg_b(32);cg_b(36);cg_b(57);cg_b(44);cg_b(32);cg_b(37);cg_b(101);cg_b(97);cg_b(120);cg_nl();
    cg_b(115);cg_b(121);cg_b(115);cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b51: munmap(addr, len) -> rax
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(49);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(108);cg_b(32);cg_b(36);cg_b(49);cg_b(49);cg_b(44);cg_b(32);cg_b(37);cg_b(101);cg_b(97);cg_b(120);cg_nl();
    cg_b(115);cg_b(121);cg_b(115);cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b52: load_u8(addr) -> u8: movzbl (%rdi), %eax; ret
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(50);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(122);cg_b(98);cg_b(108);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(101);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b53: store_u8(addr, val) -> void: movb %sil, (%rdi); ret
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(51);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(98);cg_b(32);cg_b(37);cg_b(115);cg_b(105);cg_b(108);cg_b(44);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(41);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b54: load_i64(addr) -> i64: movq (%rdi), %rax; ret
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(52);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(41);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b55: store_i64(addr, val) -> void: movq %rsi, (%rdi); ret
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(53);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_b(44);cg_b(32);cg_b(40);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(41);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    // rt_b56: syscall(num, a1, a2, a3, a4, a5) -> i64
    cg_b(114);cg_b(116);cg_b(95);cg_b(98);cg_b(53);cg_b(54);cg_b(58);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(97);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(115);cg_b(105);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(99);cg_b(120);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(100);cg_b(120);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(49);cg_b(48);cg_nl();
    cg_b(109);cg_b(111);cg_b(118);cg_b(113);cg_b(32);cg_b(37);cg_b(114);cg_b(57);cg_b(44);cg_b(32);cg_b(37);cg_b(114);cg_b(56);cg_nl();
    cg_b(115);cg_b(121);cg_b(115);cg_b(99);cg_b(97);cg_b(108);cg_b(108);cg_nl();
    cg_b(114);cg_b(101);cg_b(116);cg_nl();
    return;
}

function cg_emit_bss(): void {
    // .bss\n.align 8\nrt_argc: .space 8\nrt_argv: .space 8\n
    cg_b(46); cg_b(98); cg_b(115); cg_b(115); cg_nl();
    cg_b(114); cg_b(116); cg_b(95); cg_b(97); cg_b(114); cg_b(103); cg_b(99); cg_b(58); cg_sp();
    cg_b(46); cg_b(115); cg_b(112); cg_b(97); cg_b(99); cg_b(101); cg_sp(); cg_b(56); cg_nl();
    cg_b(114); cg_b(116); cg_b(95); cg_b(97); cg_b(114); cg_b(103); cg_b(118); cg_b(58); cg_sp();
    cg_b(46); cg_b(115); cg_b(112); cg_b(97); cg_b(99); cg_b(101); cg_sp(); cg_b(56); cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(102);cg_b(100);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(112);cg_b(111);cg_b(115);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(108);cg_b(101);cg_b(110);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(102);cg_b(100);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(112);cg_b(111);cg_b(115);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(56);cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(114);cg_b(98);cg_b(117);cg_b(102);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(54);cg_b(53);cg_b(53);cg_b(51);cg_b(54);cg_nl();
    cg_b(114);cg_b(116);cg_b(95);cg_b(119);cg_b(98);cg_b(117);cg_b(102);cg_b(58);cg_b(32);cg_b(46);cg_b(115);cg_b(112);cg_b(97);cg_b(99);cg_b(101);cg_b(32);cg_b(54);cg_b(53);cg_b(53);cg_b(51);cg_b(54);cg_nl();

    var scnt: i64 = g_state[8];
    var s: i64 = 0;
    while (s < scnt) {
        var sb: i64 = s * 8;
        if (sym_get(sb + 0) == 6) {
            var sid: i64 = sym_get(sb + 2);
            var alen: i64 = cc_lo(sym_get(sb + 7));
            var eb: i64 = mc_type_bytes(sym_get(sb + 1));
            cg_b(115); cg_int(sid); cg_b(58); cg_sp();
            cg_b(46); cg_b(115); cg_b(112); cg_b(97); cg_b(99); cg_b(101); cg_sp();
            cg_int(alen * eb); cg_nl();
        }
        s = s + 1;
    }
    return;
}

function cg_emit_rodata(): void {
    if (g_state[40] <= 0) {
        return;
    }
    // .section .rodata
    cg_b(46);cg_b(115);cg_b(101);cg_b(99);cg_b(116);cg_b(105);cg_b(111);cg_b(110);cg_b(32);cg_b(46);cg_b(114);cg_b(111);cg_b(100);cg_b(97);cg_b(116);cg_b(97);cg_nl();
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
                if (cc_src_byte(p) == 92 && p + 1 < pend) {
                    p = p + 2;
                } else {
                    p = p + 1;
                }
                dlen = dlen + 1;
            }
            // .align 8
            cg_b(46);cg_b(97);cg_b(108);cg_b(105);cg_b(103);cg_b(110);cg_b(32);cg_b(56);cg_nl();
            // str_d<sid>:
            cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(100);cg_int(sid);cg_b(58);cg_nl();
            // .quad str_b<sid>
            cg_b(46);cg_b(113);cg_b(117);cg_b(97);cg_b(100);cg_b(32);cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(98);cg_int(sid);cg_nl();
            // .quad <dlen>
            cg_b(46);cg_b(113);cg_b(117);cg_b(97);cg_b(100);cg_b(32);cg_int(dlen);cg_nl();
            // str_b<sid>:
            cg_b(115);cg_b(116);cg_b(114);cg_b(95);cg_b(98);cg_int(sid);cg_b(58);cg_nl();
            p = off + 1;
            while (p < pend) {
                var ch: i64 = cc_src_byte(p);
                if (ch == 92 && p + 1 < pend) {
                    var esc: i64 = cc_src_byte(p + 1);
                    if (esc == 110) { ch = 10; }
                    else { ch = esc; }
                    p = p + 2;
                } else {
                    p = p + 1;
                }
                cg_b(46);cg_b(98);cg_b(121);cg_b(116);cg_b(101);cg_b(32);cg_int(ch);cg_nl();
            }
        }
        i = i + 1;
    }
    return;
}

function codegen_x64_run(): i64 {
    // Hard gate: never emit assembly unless Verdict approved
    if (g_state[24] != 1) {
        return 5;
    }

    g_state[25] = 0;
    cg_emit_text_header();

    var fid: i64 = 0;
    var fcnt: i64 = g_state[9];
    while (fid < fcnt) {
        cg_emit_func_ir(fid);
        fid = fid + 1;
    }

    cg_emit_rt_helpers();
    cg_emit_rodata();
    cg_emit_bss();
    return 0;
}
