// Assay v0.3 Self-Hosted Compiler — Direct Linux x86_64 ELF64 Emitter
// Emits a standalone static ELF64 executable directly into out_asm_buf.
// Zero GNU as, zero GNU ld, zero libc, zero section headers.
// Pure Assay v0.2 syntax so both assay-seed and archive/stage0 compile it.

// ---------------------------------------------------------------------------
// Static tables & relocation buffers (BSS)
// ---------------------------------------------------------------------------
var e64_rt_off: array[i64, 64] = [0; 64];
var e64_fx_cnt: array[i64, 4] = [0; 4];

// e64_state[0]=cursor, [1]=bss_total, [2]=bss_vaddr, [3]=overflow
// e64_state[4]=fx_ptr, [5]=fx_cap (entries x 24 B), [6]=lbl_ptr, [7]=lbl_cap (entries x 8 B)
// e64_state[8]=func_ptr, [9]=func_cap, [10]=epi_ptr, [11]=epi_cap
// e64_state[12]=sarr_ptr, [13]=sarr_cap, [14]=str_ptr, [15]=str_cap
var e64_state: array[i64, 16] = [0; 16];

function e64_tbl_put(ptr_slot: i64, cap_slot: i64, min_cap: i64, idx: i64, val: i64): void {
    if (idx < 0) { return; }
    var cap: i64 = e64_state[cap_slot];
    if (idx >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < min_cap) { ncap = min_cap; }
        while (idx >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(e64_state[ptr_slot], cap * 8, ncap * 8);
        if (np == 0) { e64_state[3] = 1; return; }
        e64_state[ptr_slot] = np;
        e64_state[cap_slot] = ncap;
    }
    store_i64(e64_state[ptr_slot] + idx * 8, val);
    return;
}

function e64_func_get(i: i64): i64 { return load_i64(e64_state[8] + i * 8); }
function e64_func_put(i: i64, v: i64): void { e64_tbl_put(8, 9, 1024, i, v); return; }
function e64_epi_get(i: i64): i64 { return load_i64(e64_state[10] + i * 8); }
function e64_epi_put(i: i64, v: i64): void { e64_tbl_put(10, 11, 1024, i, v); return; }
function e64_sarr_get(i: i64): i64 { return load_i64(e64_state[12] + i * 8); }
function e64_sarr_put(i: i64, v: i64): void { e64_tbl_put(12, 13, 256, i, v); return; }
function e64_str_get(i: i64): i64 { return load_i64(e64_state[14] + i * 8); }
function e64_str_put(i: i64, v: i64): void { e64_tbl_put(14, 15, 512, i, v); return; }

// ---------------------------------------------------------------------------
// Little-endian byte emission & patching into out_asm_buf (cap 8 MB)
// ---------------------------------------------------------------------------
function e64_i64_to_u8(v: i64): u8 {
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

function e64_set_u8(p: i64, v: i64): void {
    if (!out_set_u8(p, e64_i64_to_u8(v))) {
        e64_state[3] = 1;
    }
    return;
}

function e64_u8(b: i64): void {
    var p: i64 = e64_state[0];
    e64_set_u8(p, b);
    e64_state[0] = p + 1;
    return;
}

function e64_u16(v: i64): void {
    e64_u8(v);
    e64_u8(v >> 8);
    return;
}

function e64_u32(v: i64): void {
    e64_u8(v);
    e64_u8(v >> 8);
    e64_u8(v >> 16);
    e64_u8(v >> 24);
    return;
}

function e64_u64(v: i64): void {
    e64_u32(v);
    e64_u32(v >> 32);
    return;
}

function e64_patch_u32(p: i64, v: i64): void {
    e64_set_u8(p, v);
    e64_set_u8(p + 1, v >> 8);
    e64_set_u8(p + 2, v >> 16);
    e64_set_u8(p + 3, v >> 24);
    return;
}

function e64_patch_u64(p: i64, v: i64): void {
    e64_patch_u32(p, v);
    e64_patch_u32(p + 4, v >> 32);
    return;
}

function e64_align(pow2: i64): void {
    var mask: i64 = pow2 - 1;
    while ((e64_state[0] & mask) != 0) {
        e64_u8(0);
    }
    return;
}

function e64_fx_get(idx: i64, field: i64): i64 {
    return load_i64(e64_state[4] + (idx * 24) + (field * 8));
}

function e64_fx_add(pos: i64, kind: i64, id: i64): void {
    var c: i64 = e64_fx_cnt[0];
    var cap: i64 = e64_state[5];
    if (c >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 4096) { ncap = 4096; }
        var np: i64 = arena_grow_u8(e64_state[4], cap * 24, ncap * 24);
        if (np == 0) { e64_state[3] = 1; return; }
        e64_state[4] = np;
        e64_state[5] = ncap;
    }
    var off: i64 = e64_state[4] + (c * 24);
    store_i64(off + 0, pos);
    store_i64(off + 8, kind);
    store_i64(off + 16, id);
    e64_fx_cnt[0] = c + 1;
    return;
}

function e64_lbl_put(lid: i64, off: i64): void {
    if (lid < 0) { return; }
    var cap: i64 = e64_state[7];
    if (lid >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 4096) { ncap = 4096; }
        while (lid >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(e64_state[6], cap * 8, ncap * 8);
        if (np == 0) { e64_state[3] = 1; return; }
        e64_state[6] = np;
        e64_state[7] = ncap;
    }
    store_i64(e64_state[6] + (lid * 8), off);
    return;
}

function e64_lbl_get(lid: i64): i64 {
    if (lid < 0 || lid >= e64_state[7]) { return 0; }
    return load_i64(e64_state[6] + (lid * 8));
}

// Emit 64-bit absolute move into %rax/%rcx/%rdx/%rsi/%rdi with BSS fixup
function e64_mov_bss_rax(off: i64): void {
    e64_u8(72); e64_u8(184);
    e64_fx_add(e64_state[0], 5, off);
    e64_u64(0);
    return;
}

function e64_mov_bss_rcx(off: i64): void {
    e64_u8(72); e64_u8(185);
    e64_fx_add(e64_state[0], 5, off);
    e64_u64(0);
    return;
}

function e64_mov_bss_rdx(off: i64): void {
    e64_u8(72); e64_u8(186);
    e64_fx_add(e64_state[0], 5, off);
    e64_u64(0);
    return;
}

function e64_mov_bss_rsi(off: i64): void {
    e64_u8(72); e64_u8(190);
    e64_fx_add(e64_state[0], 5, off);
    e64_u64(0);
    return;
}

function e64_mov_bss_rdi(off: i64): void {
    e64_u8(72); e64_u8(191);
    e64_fx_add(e64_state[0], 5, off);
    e64_u64(0);
    return;
}

// Emit movabsq $imm, %rax / %rdx
function e64_imm_rax(imm: i64): void {
    e64_u8(72); e64_u8(184); e64_u64(imm);
    return;
}

function e64_imm_rdx(imm: i64): void {
    e64_u8(72); e64_u8(186); e64_u64(imm);
    return;
}

function e64_imm_rdi(imm: i64): void {
    e64_u8(72); e64_u8(191); e64_u64(imm);
    return;
}

function e64_imm_rsi(imm: i64): void {
    e64_u8(72); e64_u8(190); e64_u64(imm);
    return;
}

// Frame slot helpers: offset = -((slot+1)*8)
function e64_slot_disp(slot: i64): i64 {
    return 0 - ((slot + 1) * 8);
}

function e64_load_rax(slot: i64): void {
    e64_u8(72); e64_u8(139); e64_u8(133); e64_u32(e64_slot_disp(slot));
    return;
}

function e64_load_rcx(slot: i64): void {
    e64_u8(72); e64_u8(139); e64_u8(141); e64_u32(e64_slot_disp(slot));
    return;
}

function e64_store_rax(slot: i64): void {
    e64_u8(72); e64_u8(137); e64_u8(133); e64_u32(e64_slot_disp(slot));
    return;
}

function e64_store_arg_reg(pi: i64, slot: i64): void {
    var d: i64 = e64_slot_disp(slot);
    if (pi == 0) { e64_u8(72); e64_u8(137); e64_u8(189); e64_u32(d); return; } // rdi
    if (pi == 1) { e64_u8(72); e64_u8(137); e64_u8(181); e64_u32(d); return; } // rsi
    if (pi == 2) { e64_u8(72); e64_u8(137); e64_u8(149); e64_u32(d); return; } // rdx
    if (pi == 3) { e64_u8(72); e64_u8(137); e64_u8(141); e64_u32(d); return; } // rcx
    if (pi == 4) { e64_u8(76); e64_u8(137); e64_u8(133); e64_u32(d); return; } // r8
    e64_u8(76); e64_u8(137); e64_u8(141); e64_u32(d);                         // r9
    return;
}

function e64_mov_rax_arg(ai: i64): void {
    if (ai == 0) { e64_u8(72); e64_u8(137); e64_u8(199); return; } // rdi
    if (ai == 1) { e64_u8(72); e64_u8(137); e64_u8(198); return; } // rsi
    if (ai == 2) { e64_u8(72); e64_u8(137); e64_u8(194); return; } // rdx
    if (ai == 3) { e64_u8(72); e64_u8(137); e64_u8(193); return; } // rcx
    if (ai == 4) { e64_u8(73); e64_u8(137); e64_u8(192); return; } // r8
    e64_u8(73); e64_u8(137); e64_u8(193);                          // r9
    return;
}

function e64_call_fn(fid: i64): void {
    e64_u8(232);
    e64_fx_add(e64_state[0], 2, fid);
    e64_u32(0);
    return;
}

function e64_call_rt(hid: i64): void {
    e64_u8(232);
    e64_fx_add(e64_state[0], 3, hid);
    e64_u32(0);
    return;
}

function e64_jmp_rel_rt(hid: i64): void {
    e64_u8(233);
    e64_fx_add(e64_state[0], 3, hid);
    e64_u32(0);
    return;
}

function e64_jmp_local(fid: i64, lbl: i64): void {
    e64_u8(233);
    e64_fx_add(e64_state[0], 1, fid * 1024 + lbl);
    e64_u32(0);
    return;
}

function e64_jz_local(fid: i64, lbl: i64): void {
    e64_u8(15); e64_u8(132);
    e64_fx_add(e64_state[0], 1, fid * 1024 + lbl);
    e64_u32(0);
    return;
}

function e64_jmp_epi(fid: i64): void {
    e64_u8(233);
    e64_fx_add(e64_state[0], 6, fid);
    e64_u32(0);
    return;
}

function e64_oob_check(len: i64): void {
    // movabs $len, %rdx; cmp %rdx, %rcx; jae rt_oob
    e64_imm_rdx(len);
    e64_u8(72); e64_u8(57); e64_u8(209);
    e64_u8(15); e64_u8(131);
    e64_fx_add(e64_state[0], 3, 0);
    e64_u32(0);
    return;
}

// ---------------------------------------------------------------------------
// Fixed BSS layout:
//   0: rt_argc (8), 8: rt_argv (8),
//   16: rt_rfd (8), 24: rt_rpos (8), 32: rt_rlen (8),
//   40: rt_wfd (8), 48: rt_wpos (8),
//   56: rt_rbuf (65536), 65592: rt_wbuf (65536),
//   131128: static arrays
// ---------------------------------------------------------------------------
function e64_layout_bss(): void {
    var cur: i64 = 131128;
    var sc: i64 = g_state[8];
    var i: i64 = 0;
    while (i < sc) {
        var sb: i64 = i * 8;
        if (sym_get(sb) == 6) {
            var sid: i64 = sym_get(sb + 2);
            var alen: i64 = cc_lo(sym_get(sb + 7));
            var eb: i64 = mc_type_bytes(sym_get(sb + 1));
            var bytes: i64 = alen * eb;
            while ((bytes & 7) != 0) { bytes = bytes + 1; }
            if (sid >= 0) {
                e64_sarr_put(sid, cur);
            }
            cur = cur + bytes;
        }
        i = i + 1;
    }
    e64_state[1] = cur;
    return;
}

// ---------------------------------------------------------------------------
// ELF64 Header (64 bytes) + 2 PT_LOAD Program Headers (112 bytes)
// ---------------------------------------------------------------------------
function e64_emit_headers(): void {
    // Magic + EI_CLASS(2=64) + EI_DATA(1=LE) + EI_VERSION(1) + OSABI(0) + pad
    e64_u8(127); e64_u8(69); e64_u8(76); e64_u8(70);
    e64_u8(2); e64_u8(1); e64_u8(1); e64_u8(0);
    e64_u64(0);
    // e_type = ET_EXEC (2), e_machine = EM_X86_64 (62), e_version = 1
    e64_u16(2);
    e64_u16(62);
    e64_u32(1);
    // e_entry = 0x401000 (4198400)
    e64_u64(4198400);
    // e_phoff = 64, e_shoff = 0, e_flags = 0
    e64_u64(64);
    e64_u64(0);
    e64_u32(0);
    // e_ehsize=64, e_phentsize=56, e_phnum=2, e_shentsize=64, e_shnum=0, e_shstrndx=0
    e64_u16(64);
    e64_u16(56);
    e64_u16(2);
    e64_u16(64);
    e64_u16(0);
    e64_u16(0);

    // PT_LOAD #0: .text + .rodata (offset 0x1000 -> vaddr 0x401000, R+X = 5)
    e64_u32(1);           // p_type = PT_LOAD
    e64_u32(5);           // p_flags = PF_R | PF_X
    e64_u64(4096);        // p_offset = 0x1000
    e64_u64(4198400);     // p_vaddr  = 0x401000
    e64_u64(4198400);     // p_paddr  = 0x401000
    e64_u64(0);           // p_filesz (patched)
    e64_u64(0);           // p_memsz  (patched)
    e64_u64(4096);        // p_align

    // PT_LOAD #1: .bss (filesz=0, memsz=bss_total, R+W = 6)
    e64_u32(1);           // p_type = PT_LOAD
    e64_u32(6);           // p_flags = PF_R | PF_W
    e64_u64(0);           // p_offset
    e64_u64(0);           // p_vaddr (patched)
    e64_u64(0);           // p_paddr (patched)
    e64_u64(0);           // p_filesz = 0
    e64_u64(0);           // p_memsz (patched)
    e64_u64(4096);        // p_align

    // Pad to file offset 0x1000 (4096)
    while (e64_state[0] < 4096) {
        e64_u8(0);
    }
    return;
}

// ---------------------------------------------------------------------------
// _start entry at 0x401000
// ---------------------------------------------------------------------------
function e64_emit_start(): void {
    // movq 0(%rsp), %rax -> 48 8B 04 24
    e64_u8(72); e64_u8(139); e64_u8(4); e64_u8(36);
    // movabs $rt_argc, %rcx; movq %rax, (%rcx)
    e64_mov_bss_rcx(0);
    e64_u8(72); e64_u8(137); e64_u8(1);
    // leaq 8(%rsp), %rax -> 48 8D 44 24 08
    e64_u8(72); e64_u8(141); e64_u8(68); e64_u8(36); e64_u8(8);
    // movabs $rt_argv, %rcx; movq %rax, (%rcx)
    e64_mov_bss_rcx(8);
    e64_u8(72); e64_u8(137); e64_u8(1);
    // rt_rfd = -1, rt_wfd = -1
    e64_imm_rax(0 - 1);
    e64_mov_bss_rcx(16);
    e64_u8(72); e64_u8(137); e64_u8(1);
    e64_mov_bss_rcx(40);
    e64_u8(72); e64_u8(137); e64_u8(1);
    // call f<main_id>
    e64_call_fn(g_state[10]);
    // push %rax; sub $8, %rsp; call rt_wflush; add $8, %rsp; pop %rdi
    e64_u8(80);
    e64_u8(72); e64_u8(131); e64_u8(236); e64_u8(8);
    e64_call_rt(2);
    e64_u8(72); e64_u8(131); e64_u8(196); e64_u8(8);
    e64_u8(95);
    // mov $60, %rax; syscall
    e64_imm_rax(60);
    e64_u8(15); e64_u8(5);
    return;
}

// ---------------------------------------------------------------------------
// Binary / comparison ALU opcode emitter (%rax lhs, %rcx rhs -> %rax)
// ---------------------------------------------------------------------------
function e64_emit_alu_op(op: i64): void {
    if (op == 6) { e64_u8(72); e64_u8(1); e64_u8(200); return; }           // add %rcx, %rax
    if (op == 7) { e64_u8(72); e64_u8(41); e64_u8(200); return; }          // sub %rcx, %rax
    if (op == 8) { e64_u8(72); e64_u8(15); e64_u8(175); e64_u8(193); return; } // imul %rcx, %rax
    if (op == 9 || op == 10) {
        e64_u8(72); e64_u8(153);                                            // cqo
        e64_u8(72); e64_u8(247); e64_u8(249);                               // idiv %rcx
        if (op == 10) { e64_u8(72); e64_u8(137); e64_u8(208); }            // mov %rdx, %rax
        return;
    }
    if (op == 25) { e64_u8(72); e64_u8(33); e64_u8(200); return; }          // and %rcx, %rax
    if (op == 26) { e64_u8(72); e64_u8(9); e64_u8(200); return; }           // or %rcx, %rax
    if (op == 27) { e64_u8(72); e64_u8(49); e64_u8(200); return; }          // xor %rcx, %rax
    if (op == 29) { e64_u8(72); e64_u8(211); e64_u8(224); return; }         // shl %cl, %rax
    if (op == 30) { e64_u8(72); e64_u8(211); e64_u8(232); return; }         // shr %cl, %rax
    // cmp %rcx, %rax
    e64_u8(72); e64_u8(57); e64_u8(200);
    // setCC %al
    e64_u8(15);
    if (op == 12) { e64_u8(148); } // sete
    if (op == 13) { e64_u8(149); } // setne
    if (op == 14) { e64_u8(156); } // setl
    if (op == 15) { e64_u8(158); } // setle
    if (op == 16) { e64_u8(159); } // setg
    if (op == 17) { e64_u8(157); } // setge
    e64_u8(192);
    // movzbq %al, %rax
    e64_u8(72); e64_u8(15); e64_u8(182); e64_u8(192);
    return;
}

// ---------------------------------------------------------------------------
// Emit one function's IR directly as x86_64 machine code
// ---------------------------------------------------------------------------
function e64_emit_func(fid: i64): void {
    e64_func_put(fid, e64_state[0]);
    var fb: i64 = fid * 8;
    var pcnt: i64 = func_get(fb + 2);
    var fbytes: i64 = func_get(fb + 4);
    var start: i64 = func_get(fb + 5);
    var cnt: i64 = func_get(fb + 6);
    var end: i64 = start + cnt;

    // push %rbp; mov %rsp, %rbp; sub $fbytes, %rsp
    e64_u8(85);
    e64_u8(72); e64_u8(137); e64_u8(229);
    if (fbytes > 0) {
        e64_u8(72); e64_u8(129); e64_u8(236); e64_u32(fbytes);
    }
    var pi: i64 = 0;
    while (pi < pcnt) {
        e64_store_arg_reg(pi, pi);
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
            var lid: i64 = fid * 1024 + dst;
            e64_lbl_put(lid, e64_state[0]);
        }
        if (op == 4) {
            e64_imm_rax(imm);
            e64_store_rax(dst);
        }
        if (op == 5) {
            e64_load_rax(s1);
            e64_store_rax(dst);
        }
        if ((op >= 6 && op <= 10) || (op >= 12 && op <= 17) || (op >= 25 && op <= 27) || op == 29 || op == 30) {
            e64_load_rax(s1);
            e64_load_rcx(s2);
            e64_emit_alu_op(op);
            e64_store_rax(dst);
        }
        if (op == 11) {
            e64_load_rax(s1);
            e64_u8(72); e64_u8(247); e64_u8(216); // neg %rax
            e64_store_rax(dst);
        }
        if (op == 18) {
            e64_load_rax(s1);
            e64_u8(72); e64_u8(131); e64_u8(240); e64_u8(1); // xor $1, %rax
            e64_store_rax(dst);
        }
        if (op == 28) {
            e64_load_rax(s1);
            e64_u8(72); e64_u8(247); e64_u8(208); // not %rax
            if (ty == 2) {
                e64_u8(72); e64_u8(37); e64_u32(255); // and $255, %rax
            }
            e64_store_rax(dst);
        }
        if (op == 19) {
            e64_jmp_local(fid, dst);
        }
        if (op == 20) {
            e64_load_rax(s1);
            e64_u8(72); e64_u8(133); e64_u8(192); // test %rax, %rax
            e64_jz_local(fid, dst);
        }
        if (op == 21) {
            if (arg_sp >= 0 && arg_sp < 64) {
                arg_stk[arg_sp] = s1;
                arg_sp = arg_sp + 1;
            }
        }
        if (op == 22) {
            var base_sp: i64 = arg_sp - s2;
            if (base_sp < 0) { base_sp = 0; }
            var ai: i64 = 0;
            while (ai < s2 && ai < 6) {
                e64_load_rax(arg_stk[base_sp + ai]);
                e64_mov_rax_arg(ai);
                ai = ai + 1;
            }
            arg_sp = base_sp;
            e64_call_fn(s1);
            if (dst >= 0) { e64_store_rax(dst); }
        }
        if (op == 23) {
            if (s1 >= 0) { e64_load_rax(s1); }
            e64_jmp_epi(fid);
        }
        if (op == 24) {
            e64_load_rax(s1);
            e64_mov_rax_arg(0);
            e64_call_rt(1);
        }
        if (op == 31 || op == 33) {
            // OP_ARR_INIT / OP_ARR_STORE: base=dst, idx=s1, val=s2, len=imm
            e64_load_rcx(s1);
            e64_oob_check(imm);
            e64_u8(72); e64_u8(247); e64_u8(217); // neg %rcx
            e64_load_rax(s2);
            // mov %rax, disp32(%rbp, %rcx, 8)
            e64_u8(72); e64_u8(137); e64_u8(132); e64_u8(205); e64_u32(e64_slot_disp(dst));
        }
        if (op == 32) {
            // OP_ARR_LOAD: dst=res, idx=s1, base=s2, len=imm
            e64_load_rcx(s1);
            e64_oob_check(imm);
            e64_u8(72); e64_u8(247); e64_u8(217); // neg %rcx
            e64_u8(72); e64_u8(139); e64_u8(132); e64_u8(205); e64_u32(e64_slot_disp(s2));
            e64_store_rax(dst);
        }
        if (op == 34) {
            // OP_SARR_LOAD: dst=res, idx=s1, sarr=s2, len=imm
            e64_load_rcx(s1);
            e64_oob_check(imm);
            e64_mov_bss_rax(e64_sarr_get(s2));
            if (ty == 2) {
                e64_u8(72); e64_u8(15); e64_u8(182); e64_u8(4); e64_u8(8); // movzbq (%rax,%rcx,1), %rax
            } else {
                e64_u8(72); e64_u8(139); e64_u8(4); e64_u8(200); // mov (%rax,%rcx,8), %rax
            }
            e64_store_rax(dst);
        }
        if (op == 35) {
            // OP_SARR_STORE: sarr=dst, idx=s1, val=s2, len=imm
            e64_load_rcx(s1);
            e64_oob_check(imm);
            e64_mov_bss_rdx(e64_sarr_get(dst));
            e64_load_rax(s2);
            if (ty == 2) {
                e64_u8(136); e64_u8(4); e64_u8(10); // mov %al, (%rdx,%rcx,1)
            } else {
                e64_u8(72); e64_u8(137); e64_u8(4); e64_u8(202); // mov %rax, (%rdx,%rcx,8)
            }
        }
        if ((op >= 36 && op <= 46) || (op >= 48 && op <= 56)) {
            var bbase: i64 = arg_sp - s1;
            if (bbase < 0) { bbase = 0; }
            var bi: i64 = 0;
            while (bi < s1 && bi < 6) {
                e64_load_rax(arg_stk[bbase + bi]);
                e64_mov_rax_arg(bi);
                bi = bi + 1;
            }
            arg_sp = bbase;
            e64_call_rt(op);
            if (dst >= 0) { e64_store_rax(dst); }
        }
        if (op == 47) {
            // OP_STR_CONST: movabs $str_d<imm>, %rax; store to dst
            e64_u8(72); e64_u8(184);
            e64_fx_add(e64_state[0], 4, imm);
            e64_u64(0);
            e64_store_rax(dst);
        }
        i = i + 1;
    }

    // Epilogue: mov %rbp, %rsp; pop %rbp; ret
    e64_epi_put(fid, e64_state[0]);
    e64_u8(72); e64_u8(137); e64_u8(236);
    e64_u8(93);
    e64_u8(195);
    return;
}

// ---------------------------------------------------------------------------
// Runtime helper emitters (pure x86_64 machine code)
// ---------------------------------------------------------------------------
function e64_emit_rt_helpers(): void {
    // [0] rt_oob: exit(134)
    e64_rt_off[0] = e64_state[0];
    e64_imm_rdi(134);
    e64_imm_rax(60);
    e64_u8(15); e64_u8(5);

    // [44] rt_b44: write_byte(u8) -> sys_write(1, &b, 1)
    e64_rt_off[44] = e64_state[0];
    e64_u8(87);                                     // push %rdi
    e64_u8(72); e64_u8(137); e64_u8(230);          // mov %rsp, %rsi
    e64_imm_rdi(1);
    e64_imm_rdx(1);
    e64_imm_rax(1);
    e64_u8(15); e64_u8(5);                          // syscall
    e64_u8(95);                                     // pop %rdi
    e64_u8(195);                                    // ret

    // [36] rt_b36: arg_count() -> rt_argc
    e64_rt_off[36] = e64_state[0];
    e64_mov_bss_rax(0);
    e64_u8(72); e64_u8(139); e64_u8(0);            // mov (%rax), %rax
    e64_u8(195);

    // [2] rt_wflush: flush 64 KB buffered write stream
    e64_rt_off[2] = e64_state[0];
    e64_mov_bss_rax(48);
    e64_u8(72); e64_u8(139); e64_u8(16);           // mov (%rax), %rdx (rt_wpos)
    e64_u8(72); e64_u8(133); e64_u8(210);          // test %rdx, %rdx
    e64_u8(126); var j_wf_ok1: i64 = e64_state[0]; e64_u8(0); // jle .wf_ok
    e64_mov_bss_rax(40);
    e64_u8(72); e64_u8(139); e64_u8(56);           // mov (%rax), %rdi (rt_wfd)
    e64_u8(72); e64_u8(133); e64_u8(255);          // test %rdi, %rdi
    e64_u8(120); var j_wf_err1: i64 = e64_state[0]; e64_u8(0); // js .wf_err
    e64_mov_bss_rsi(65592);                        // movabs $rt_wbuf, %rsi
    var wf_loop: i64 = e64_state[0];
    e64_imm_rax(1);
    e64_u8(15); e64_u8(5);                         // syscall
    e64_u8(72); e64_u8(133); e64_u8(192);          // test %rax, %rax
    e64_u8(120); var j_wf_ret: i64 = e64_state[0]; e64_u8(0); // js .wf_ret
    e64_u8(116); var j_wf_err2: i64 = e64_state[0]; e64_u8(0); // jz .wf_err
    e64_u8(72); e64_u8(1); e64_u8(198);            // add %rax, %rsi
    e64_u8(72); e64_u8(41); e64_u8(194);           // sub %rax, %rdx
    e64_u8(127); e64_u8(wf_loop - (e64_state[0] + 1)); // jg wf_loop
    e64_mov_bss_rax(48);
    e64_u8(72); e64_u8(199); e64_u8(0); e64_u32(0); // movq $0, (%rax)
    var wf_ok: i64 = e64_state[0];
    e64_u8(72); e64_u8(49); e64_u8(192);           // xor %rax, %rax
    e64_u8(195);
    var wf_err: i64 = e64_state[0];
    e64_imm_rax(0 - 1);
    var wf_ret: i64 = e64_state[0];
    e64_u8(195);
    e64_set_u8(j_wf_ok1, (wf_ok - (j_wf_ok1 + 1)) & 255);
    e64_set_u8(j_wf_err1, (wf_err - (j_wf_err1 + 1)) & 255);
    e64_set_u8(j_wf_err2, (wf_err - (j_wf_err2 + 1)) & 255);
    e64_set_u8(j_wf_ret, (wf_ret - (j_wf_ret + 1)) & 255);

    // [1] rt_wi: write(i64) decimal + newline to stdout
    e64_rt_off[1] = e64_state[0];
    e64_u8(72); e64_u8(131); e64_u8(236); e64_u8(40); // sub $40, %rsp
    e64_u8(72); e64_u8(137); e64_u8(248);             // mov %rdi, %rax
    e64_u8(77); e64_u8(49); e64_u8(192);              // xor %r8, %r8
    e64_u8(72); e64_u8(133); e64_u8(192);             // test %rax, %rax
    e64_u8(121); var j_wi_pos: i64 = e64_state[0]; e64_u8(0); // jns .pos
    e64_u8(73); e64_u8(199); e64_u8(192); e64_u32(1); // mov $1, %r8
    e64_u8(72); e64_u8(247); e64_u8(216);             // neg %rax
    var wi_pos: i64 = e64_state[0];
    e64_set_u8(j_wi_pos, (wi_pos - (j_wi_pos + 1)) & 255);
    e64_u8(76); e64_u8(141); e64_u8(76); e64_u8(36); e64_u8(32); // lea 32(%rsp), %r9
    e64_u8(76); e64_u8(137); e64_u8(201);             // mov %r9, %rcx
    e64_u8(72); e64_u8(255); e64_u8(201);             // dec %rcx
    e64_u8(198); e64_u8(1); e64_u8(10);               // movb $10, (%rcx)
    e64_imm_rsi(10);
    e64_u8(72); e64_u8(133); e64_u8(192);             // test %rax, %rax
    e64_u8(117); var j_wi_loop: i64 = e64_state[0]; e64_u8(0); // jnz .loop
    e64_u8(72); e64_u8(255); e64_u8(201);             // dec %rcx
    e64_u8(198); e64_u8(1); e64_u8(48);               // movb $48, (%rcx)
    e64_u8(235); var j_wi_sgn1: i64 = e64_state[0]; e64_u8(0); // jmp .sign
    var wi_loop: i64 = e64_state[0];
    e64_set_u8(j_wi_loop, (wi_loop - (j_wi_loop + 1)) & 255);
    e64_u8(72); e64_u8(133); e64_u8(192);             // test %rax, %rax
    e64_u8(116); var j_wi_sgn2: i64 = e64_state[0]; e64_u8(0); // jz .sign
    e64_u8(72); e64_u8(49); e64_u8(210);              // xor %rdx, %rdx
    e64_u8(72); e64_u8(247); e64_u8(246);             // div %rsi
    e64_u8(128); e64_u8(194); e64_u8(48);             // addb $48, %dl
    e64_u8(72); e64_u8(255); e64_u8(201);             // dec %rcx
    e64_u8(136); e64_u8(17);                          // movb %dl, (%rcx)
    e64_u8(235); e64_u8(wi_loop - (e64_state[0] + 1));
    var wi_sgn: i64 = e64_state[0];
    e64_set_u8(j_wi_sgn1, (wi_sgn - (j_wi_sgn1 + 1)) & 255);
    e64_set_u8(j_wi_sgn2, (wi_sgn - (j_wi_sgn2 + 1)) & 255);
    e64_u8(77); e64_u8(133); e64_u8(192);             // test %r8, %r8
    e64_u8(116); var j_wi_sys: i64 = e64_state[0]; e64_u8(0); // jz .sys
    e64_u8(72); e64_u8(255); e64_u8(201);             // dec %rcx
    e64_u8(198); e64_u8(1); e64_u8(45);               // movb $45, (%rcx)
    var wi_sys: i64 = e64_state[0];
    e64_set_u8(j_wi_sys, (wi_sys - (j_wi_sys + 1)) & 255);
    e64_u8(72); e64_u8(137); e64_u8(206);             // mov %rcx, %rsi
    e64_u8(76); e64_u8(137); e64_u8(202);             // mov %r9, %rdx
    e64_u8(72); e64_u8(41); e64_u8(202);              // sub %rcx, %rdx
    e64_imm_rdi(1);
    e64_imm_rax(1);
    e64_u8(15); e64_u8(5);
    e64_u8(72); e64_u8(131); e64_u8(196); e64_u8(40); // add $40, %rsp
    e64_u8(195);

    // [45] rt_b45: str_len(desc) -> *(desc + 8)
    e64_rt_off[45] = e64_state[0];
    e64_u8(72); e64_u8(139); e64_u8(71); e64_u8(8);   // mov 8(%rdi), %rax
    e64_u8(195);

    // [46] rt_b46: str_byte(desc, idx) -> byte or -1
    e64_rt_off[46] = e64_state[0];
    e64_u8(72); e64_u8(133); e64_u8(246);             // test %rsi, %rsi
    e64_u8(120); var j_sb_neg1: i64 = e64_state[0]; e64_u8(0);
    e64_u8(72); e64_u8(59); e64_u8(119); e64_u8(8);   // cmp 8(%rdi), %rsi
    e64_u8(125); var j_sb_neg2: i64 = e64_state[0]; e64_u8(0);
    e64_u8(72); e64_u8(139); e64_u8(7);               // mov (%rdi), %rax
    e64_u8(72); e64_u8(15); e64_u8(182); e64_u8(4); e64_u8(48); // movzbq (%rax,%rsi,1), %rax
    e64_u8(195);
    var sb_neg: i64 = e64_state[0];
    e64_set_u8(j_sb_neg1, (sb_neg - (j_sb_neg1 + 1)) & 255);
    e64_set_u8(j_sb_neg2, (sb_neg - (j_sb_neg2 + 1)) & 255);
    e64_imm_rax(0 - 1);
    e64_u8(195);

    // [37] rt_b37: arg_len(idx)
    e64_rt_off[37] = e64_state[0];
    e64_u8(72); e64_u8(133); e64_u8(255);             // test %rdi, %rdi
    e64_u8(120); var j_al_neg1: i64 = e64_state[0]; e64_u8(0);
    e64_mov_bss_rax(0);
    e64_u8(72); e64_u8(59); e64_u8(56);               // cmp (%rax), %rdi
    e64_u8(125); var j_al_neg2: i64 = e64_state[0]; e64_u8(0);
    e64_mov_bss_rax(8);
    e64_u8(72); e64_u8(139); e64_u8(0);               // mov (%rax), %rax (argv)
    e64_u8(72); e64_u8(139); e64_u8(52); e64_u8(248); // mov (%rax,%rdi,8), %rsi
    e64_u8(72); e64_u8(49); e64_u8(192);              // xor %rax, %rax
    var al_loop: i64 = e64_state[0];
    e64_u8(128); e64_u8(60); e64_u8(6); e64_u8(0);    // cmpb $0, (%rsi,%rax,1)
    e64_u8(116); var j_al_done: i64 = e64_state[0]; e64_u8(0);
    e64_u8(72); e64_u8(255); e64_u8(192);             // inc %rax
    e64_u8(235); e64_u8(al_loop - (e64_state[0] + 1));
    var al_neg: i64 = e64_state[0];
    e64_imm_rax(0 - 1);
    var al_done: i64 = e64_state[0];
    e64_u8(195);
    e64_set_u8(j_al_neg1, (al_neg - (j_al_neg1 + 1)) & 255);
    e64_set_u8(j_al_neg2, (al_neg - (j_al_neg2 + 1)) & 255);
    e64_set_u8(j_al_done, (al_done - (j_al_done + 1)) & 255);

    // [38] rt_b38: arg_byte(idx, pos)
    e64_rt_off[38] = e64_state[0];
    e64_u8(72); e64_u8(133); e64_u8(255);             // test %rdi, %rdi
    e64_u8(120); var j_ab_neg1: i64 = e64_state[0]; e64_u8(0);
    e64_u8(72); e64_u8(133); e64_u8(246);             // test %rsi, %rsi
    e64_u8(120); var j_ab_neg2: i64 = e64_state[0]; e64_u8(0);
    e64_mov_bss_rax(0);
    e64_u8(72); e64_u8(59); e64_u8(56);               // cmp (%rax), %rdi
    e64_u8(125); var j_ab_neg3: i64 = e64_state[0]; e64_u8(0);
    e64_mov_bss_rax(8);
    e64_u8(72); e64_u8(139); e64_u8(0);               // mov (%rax), %rax
    e64_u8(72); e64_u8(139); e64_u8(20); e64_u8(248); // mov (%rax,%rdi,8), %rdx
    e64_u8(72); e64_u8(49); e64_u8(201);              // xor %rcx, %rcx
    var ab_loop: i64 = e64_state[0];
    e64_u8(128); e64_u8(60); e64_u8(10); e64_u8(0);   // cmpb $0, (%rdx,%rcx,1)
    e64_u8(116); var j_ab_neg4: i64 = e64_state[0]; e64_u8(0);
    e64_u8(72); e64_u8(57); e64_u8(241);              // cmp %rsi, %rcx
    e64_u8(116); var j_ab_hit: i64 = e64_state[0]; e64_u8(0);
    e64_u8(72); e64_u8(255); e64_u8(193);             // inc %rcx
    e64_u8(235); e64_u8(ab_loop - (e64_state[0] + 1));
    var ab_hit: i64 = e64_state[0];
    e64_u8(72); e64_u8(15); e64_u8(182); e64_u8(4); e64_u8(10); // movzbq (%rdx,%rcx,1), %rax
    e64_u8(195);
    var ab_neg: i64 = e64_state[0];
    e64_imm_rax(0 - 1);
    e64_u8(195);
    e64_set_u8(j_ab_neg1, (ab_neg - (j_ab_neg1 + 1)) & 255);
    e64_set_u8(j_ab_neg2, (ab_neg - (j_ab_neg2 + 1)) & 255);
    e64_set_u8(j_ab_neg3, (ab_neg - (j_ab_neg3 + 1)) & 255);
    e64_set_u8(j_ab_neg4, (ab_neg - (j_ab_neg4 + 1)) & 255);
    e64_set_u8(j_ab_hit, (ab_hit - (j_ab_hit + 1)) & 255);

    // [39] rt_b39: file_open_read(argv_idx)
    e64_rt_off[39] = e64_state[0];
    e64_u8(72); e64_u8(133); e64_u8(255);             // test %rdi, %rdi
    e64_u8(120); var j_for1: i64 = e64_state[0]; e64_u8(0);
    e64_mov_bss_rax(0);
    e64_u8(72); e64_u8(59); e64_u8(56);               // cmp (%rax), %rdi
    e64_u8(125); var j_for2: i64 = e64_state[0]; e64_u8(0);
    e64_mov_bss_rax(8);
    e64_u8(72); e64_u8(139); e64_u8(0);
    e64_u8(72); e64_u8(139); e64_u8(60); e64_u8(248); // mov (%rax,%rdi,8), %rdi
    e64_imm_rsi(0);
    e64_imm_rdx(0);
    e64_imm_rax(2);                                   // sys_open
    e64_u8(15); e64_u8(5);
    e64_u8(195);
    var for_err: i64 = e64_state[0];
    e64_imm_rax(0 - 1);
    e64_u8(195);
    e64_set_u8(j_for1, (for_err - (j_for1 + 1)) & 255);
    e64_set_u8(j_for2, (for_err - (j_for2 + 1)) & 255);

    // [40] rt_b40: file_open_write(argv_idx)
    e64_rt_off[40] = e64_state[0];
    e64_u8(72); e64_u8(133); e64_u8(255);
    e64_u8(120); var j_fow1: i64 = e64_state[0]; e64_u8(0);
    e64_mov_bss_rax(0);
    e64_u8(72); e64_u8(59); e64_u8(56);
    e64_u8(125); var j_fow2: i64 = e64_state[0]; e64_u8(0);
    e64_mov_bss_rax(8);
    e64_u8(72); e64_u8(139); e64_u8(0);
    e64_u8(72); e64_u8(139); e64_u8(60); e64_u8(248);
    e64_imm_rsi(577);                                 // O_WRONLY|O_CREAT|O_TRUNC
    e64_imm_rdx(420);                                 // 0644
    e64_imm_rax(2);
    e64_u8(15); e64_u8(5);
    e64_u8(195);
    var fow_err: i64 = e64_state[0];
    e64_imm_rax(0 - 1);
    e64_u8(195);
    e64_set_u8(j_fow1, (fow_err - (j_fow1 + 1)) & 255);
    e64_set_u8(j_fow2, (fow_err - (j_fow2 + 1)) & 255);

    // [41] rt_b41: file_read(fd) -> 64 KB buffered byte or -1
    e64_rt_off[41] = e64_state[0];
    e64_mov_bss_rax(16);
    e64_u8(72); e64_u8(59); e64_u8(56);               // cmp rt_rfd, %rdi
    e64_u8(116); var j_fr_hit: i64 = e64_state[0]; e64_u8(0);
    e64_u8(72); e64_u8(137); e64_u8(56);              // mov %rdi, rt_rfd
    e64_mov_bss_rax(24);
    e64_u8(72); e64_u8(199); e64_u8(0); e64_u32(0);   // rt_rpos = 0
    e64_mov_bss_rax(32);
    e64_u8(72); e64_u8(199); e64_u8(0); e64_u32(0);   // rt_rlen = 0
    var fr_hit: i64 = e64_state[0];
    e64_set_u8(j_fr_hit, (fr_hit - (j_fr_hit + 1)) & 255);
    e64_mov_bss_rax(24);
    e64_u8(72); e64_u8(139); e64_u8(8);               // mov rt_rpos, %rcx
    e64_mov_bss_rax(32);
    e64_u8(72); e64_u8(59); e64_u8(8);                // cmp rt_rlen, %rcx
    e64_u8(124); var j_fr_byte: i64 = e64_state[0]; e64_u8(0);
    // refill
    e64_mov_bss_rsi(56);                              // rt_rbuf
    e64_imm_rdx(65536);
    e64_imm_rax(0);                                   // sys_read
    e64_u8(15); e64_u8(5);
    e64_u8(72); e64_u8(133); e64_u8(192);             // test %rax, %rax
    e64_u8(126); var j_fr_eof: i64 = e64_state[0]; e64_u8(0);
    e64_mov_bss_rcx(32);
    e64_u8(72); e64_u8(137); e64_u8(1);               // rt_rlen = rax
    e64_u8(72); e64_u8(49); e64_u8(201);              // rcx = 0
    var fr_byte: i64 = e64_state[0];
    e64_set_u8(j_fr_byte, (fr_byte - (j_fr_byte + 1)) & 255);
    e64_mov_bss_rdx(56);                              // rt_rbuf
    e64_u8(72); e64_u8(15); e64_u8(182); e64_u8(4); e64_u8(10); // movzbq (%rdx,%rcx,1), %rax
    e64_u8(72); e64_u8(255); e64_u8(193);             // inc %rcx
    e64_mov_bss_rdx(24);
    e64_u8(72); e64_u8(137); e64_u8(10);              // rt_rpos = rcx
    e64_u8(195);
    var fr_eof: i64 = e64_state[0];
    e64_set_u8(j_fr_eof, (fr_eof - (j_fr_eof + 1)) & 255);
    e64_imm_rax(0 - 1);
    e64_u8(195);

    // [42] rt_b42: file_write(fd, byte) -> 64 KB buffered
    e64_rt_off[42] = e64_state[0];
    e64_u8(72); e64_u8(133); e64_u8(255);              // test %rdi, %rdi
    e64_u8(15); e64_u8(136); var j_fw_neg: i64 = e64_state[0]; e64_u32(0); // js rel32 .fw_neg
    e64_mov_bss_rax(40);
    e64_u8(72); e64_u8(59); e64_u8(56);               // cmp rt_wfd, %rdi
    e64_u8(116); var j_fw_same: i64 = e64_state[0]; e64_u8(0);
    e64_u8(87); e64_u8(86);                           // push rdi, rsi
    e64_u8(72); e64_u8(131); e64_u8(236); e64_u8(8);  // sub $8, %rsp
    e64_call_rt(2);                                   // rt_wflush
    e64_u8(72); e64_u8(131); e64_u8(196); e64_u8(8);  // add $8, %rsp
    e64_u8(94); e64_u8(95);                           // pop rsi, rdi
    e64_mov_bss_rax(40);
    e64_u8(72); e64_u8(137); e64_u8(56);              // rt_wfd = rdi
    var fw_same: i64 = e64_state[0];
    e64_set_u8(j_fw_same, (fw_same - (j_fw_same + 1)) & 255);
    e64_mov_bss_rax(48);
    e64_u8(72); e64_u8(139); e64_u8(8);               // mov rt_wpos, %rcx
    e64_imm_rdx(65536);
    e64_u8(72); e64_u8(57); e64_u8(209);              // cmp %rdx, %rcx
    e64_u8(124); var j_fw_put: i64 = e64_state[0]; e64_u8(0);
    e64_u8(87); e64_u8(86);
    e64_u8(72); e64_u8(131); e64_u8(236); e64_u8(8);
    e64_call_rt(2);
    e64_u8(72); e64_u8(131); e64_u8(196); e64_u8(8);
    e64_u8(94); e64_u8(95);
    e64_u8(72); e64_u8(49); e64_u8(201);              // xor %rcx, %rcx
    var fw_put: i64 = e64_state[0];
    e64_set_u8(j_fw_put, (fw_put - (j_fw_put + 1)) & 255);
    e64_mov_bss_rdx(65592);                           // rt_wbuf
    e64_u8(64); e64_u8(136); e64_u8(52); e64_u8(10);  // mov %sil, (%rdx,%rcx,1)
    e64_u8(72); e64_u8(255); e64_u8(193);             // inc %rcx
    e64_mov_bss_rdx(48);
    e64_u8(72); e64_u8(137); e64_u8(10);              // rt_wpos = rcx
    e64_imm_rax(1);
    e64_u8(195);
    var fw_neg: i64 = e64_state[0];
    e64_patch_u32(j_fw_neg, fw_neg - (j_fw_neg + 4));
    e64_imm_rax(0 - 1);
    e64_u8(195);

    // [43] rt_b43: file_close(fd)
    e64_rt_off[43] = e64_state[0];
    e64_mov_bss_rax(40);
    e64_u8(72); e64_u8(59); e64_u8(56);               // cmp rt_wfd, %rdi
    e64_u8(117); var j_fc_chk_r: i64 = e64_state[0]; e64_u8(0);
    e64_u8(87);
    e64_call_rt(2);                                   // rt_wflush
    e64_u8(95);
    e64_mov_bss_rax(40);
    e64_u8(72); e64_u8(199); e64_u8(0); e64_u32(0 - 1); // rt_wfd = -1
    var fc_chk_r: i64 = e64_state[0];
    e64_set_u8(j_fc_chk_r, (fc_chk_r - (j_fc_chk_r + 1)) & 255);
    e64_mov_bss_rax(16);
    e64_u8(72); e64_u8(59); e64_u8(56);               // cmp rt_rfd, %rdi
    e64_u8(117); var j_fc_sys: i64 = e64_state[0]; e64_u8(0);
    e64_u8(72); e64_u8(199); e64_u8(0); e64_u32(0 - 1); // rt_rfd = -1
    e64_mov_bss_rax(24);
    e64_u8(72); e64_u8(199); e64_u8(0); e64_u32(0);   // rt_rpos = 0
    e64_mov_bss_rax(32);
    e64_u8(72); e64_u8(199); e64_u8(0); e64_u32(0);   // rt_rlen = 0
    var fc_sys: i64 = e64_state[0];
    e64_set_u8(j_fc_sys, (fc_sys - (j_fc_sys + 1)) & 255);
    e64_imm_rax(3);                                   // sys_close
    e64_u8(15); e64_u8(5);
    e64_u8(195);

    // [47] rt_str_open(desc, flags, mode)
    e64_rt_off[47] = e64_state[0];
    e64_u8(72); e64_u8(129); e64_u8(236); e64_u32(4104); // sub $4104, %rsp
    e64_u8(72); e64_u8(139); e64_u8(79); e64_u8(8);      // mov 8(%rdi), %rcx (len)
    e64_imm_rax(4095);
    e64_u8(72); e64_u8(57); e64_u8(193);                 // cmp %rax, %rcx
    e64_u8(127); var j_so_err: i64 = e64_state[0]; e64_u8(0);
    e64_u8(76); e64_u8(139); e64_u8(7);                  // mov (%rdi), %r8 (ptr)
    e64_u8(73); e64_u8(137); e64_u8(241);                // mov %rsi, %r9 (flags)
    e64_u8(73); e64_u8(137); e64_u8(210);                // mov %rdx, %r10 (mode)
    e64_u8(72); e64_u8(49); e64_u8(192);                 // xor %rax, %rax
    var so_lp: i64 = e64_state[0];
    e64_u8(72); e64_u8(57); e64_u8(200);                 // cmp %rcx, %rax
    e64_u8(125); var j_so_dn: i64 = e64_state[0]; e64_u8(0);
    e64_u8(69); e64_u8(138); e64_u8(28); e64_u8(0);      // mov (%r8,%rax,1), %r11b
    e64_u8(68); e64_u8(136); e64_u8(28); e64_u8(4);      // mov %r11b, (%rsp,%rax,1)
    e64_u8(72); e64_u8(255); e64_u8(192);                // inc %rax
    e64_u8(235); e64_u8(so_lp - (e64_state[0] + 1));
    var so_dn: i64 = e64_state[0];
    e64_set_u8(j_so_dn, (so_dn - (j_so_dn + 1)) & 255);
    e64_u8(198); e64_u8(4); e64_u8(12); e64_u8(0);       // movb $0, (%rsp,%rcx,1)
    e64_u8(72); e64_u8(137); e64_u8(231);                // mov %rsp, %rdi
    e64_u8(76); e64_u8(137); e64_u8(206);                // mov %r9, %rsi
    e64_u8(76); e64_u8(137); e64_u8(210);                // mov %r10, %rdx
    e64_imm_rax(2);                                      // sys_open
    e64_u8(15); e64_u8(5);
    e64_u8(72); e64_u8(129); e64_u8(196); e64_u32(4104); // add $4104, %rsp
    e64_u8(195);
    var so_err: i64 = e64_state[0];
    e64_set_u8(j_so_err, (so_err - (j_so_err + 1)) & 255);
    e64_imm_rax(0 - 1);
    e64_u8(72); e64_u8(129); e64_u8(196); e64_u32(4104);
    e64_u8(195);

    // [48] rt_b48: file_open_read_str(desc)
    e64_rt_off[48] = e64_state[0];
    e64_imm_rsi(0);
    e64_imm_rdx(0);
    e64_jmp_rel_rt(47);

    // [49] rt_b49: file_open_write_str(desc)
    e64_rt_off[49] = e64_state[0];
    e64_imm_rsi(577);
    e64_imm_rdx(420);
    e64_jmp_rel_rt(47);

    // [50] rt_b50: mmap(addr, len, prot, flags, fd, off) -> ptr or -errno
    e64_rt_off[50] = e64_state[0];
    e64_u8(73); e64_u8(137); e64_u8(202);                // mov %rcx, %r10
    e64_imm_rax(9);                                      // sys_mmap
    e64_u8(15); e64_u8(5);
    e64_u8(195);

    // [51] rt_b51: munmap(ptr, len) -> status
    e64_rt_off[51] = e64_state[0];
    e64_imm_rax(11);                                     // sys_munmap
    e64_u8(15); e64_u8(5);
    e64_u8(195);

    // [52] rt_b52: load_u8(addr) -> u8
    e64_rt_off[52] = e64_state[0];
    e64_u8(15); e64_u8(182); e64_u8(7);                  // movzbl (%rdi), %eax
    e64_u8(195);                                         // ret

    // [53] rt_b53: store_u8(addr, val) -> void
    e64_rt_off[53] = e64_state[0];
    e64_u8(64); e64_u8(136); e64_u8(55);                 // movb %sil, (%rdi)
    e64_u8(195);                                         // ret

    // [54] rt_b54: load_i64(addr) -> i64
    e64_rt_off[54] = e64_state[0];
    e64_u8(72); e64_u8(139); e64_u8(7);                  // movq (%rdi), %rax
    e64_u8(195);                                         // ret

    // [55] rt_b55: store_i64(addr, val) -> void
    e64_rt_off[55] = e64_state[0];
    e64_u8(72); e64_u8(137); e64_u8(55);                 // movq %rsi, (%rdi)
    e64_u8(195);                                         // ret

    // [56] rt_b56: syscall(num, a1, a2, a3, a4, a5) -> i64
    e64_rt_off[56] = e64_state[0];
    e64_u8(72); e64_u8(137); e64_u8(248);                // movq %rdi, %rax
    e64_u8(72); e64_u8(137); e64_u8(247);                // movq %rsi, %rdi
    e64_u8(72); e64_u8(137); e64_u8(214);                // movq %rdx, %rsi
    e64_u8(72); e64_u8(137); e64_u8(202);                // movq %rcx, %rdx
    e64_u8(77); e64_u8(137); e64_u8(194);                // movq %r8, %r10
    e64_u8(77); e64_u8(137); e64_u8(200);                // movq %r9, %r8
    e64_u8(15); e64_u8(5);                               // syscall
    e64_u8(195);                                         // ret
    return;
}

// ---------------------------------------------------------------------------
// Emit .rodata string literals (bytes + 16-byte descriptor {ptr, len})
// ---------------------------------------------------------------------------
function e64_emit_rodata(): void {
    if (g_state[40] <= 0) {
        return;
    }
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
            e64_align(8);
            if (sid >= 0) {
                e64_str_put(sid, e64_state[0]);
            }
            // Reserve 16-byte descriptor {ptr, len}
            var desc_pos: i64 = e64_state[0];
            e64_u64(0);
            e64_u64(dlen);
            var bytes_vaddr: i64 = 4194304 + e64_state[0];
            e64_patch_u64(desc_pos, bytes_vaddr);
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
                e64_u8(ch);
            }
            e64_u8(0);
        }
        i = i + 1;
    }
    return;
}

// ---------------------------------------------------------------------------
// Backpatch all rel32 & imm64 fixups and ELF64 program headers
// ---------------------------------------------------------------------------
function e64_patch_all(): void {
    var total_end: i64 = e64_state[0];
    var tr_len: i64 = total_end - 4096;
    var bss_vaddr: i64 = 4198400 + tr_len;
    // Round bss_vaddr up to next 4096-byte page boundary
    var rem: i64 = bss_vaddr & 4095;
    if (rem != 0) {
        bss_vaddr = bss_vaddr + (4096 - rem);
    }
    e64_state[2] = bss_vaddr;

    // Patch PT_LOAD #0 p_filesz (off 64+32=96) and p_memsz (off 64+40=104)
    e64_patch_u64(96, tr_len);
    e64_patch_u64(104, tr_len);

    // Patch PT_LOAD #1 p_vaddr (120+16=136), p_paddr (144), p_memsz (160)
    e64_patch_u64(136, bss_vaddr);
    e64_patch_u64(144, bss_vaddr);
    e64_patch_u64(160, e64_state[1]);

    // Resolve fixups
    var fc: i64 = e64_fx_cnt[0];
    var k: i64 = 0;
    while (k < fc) {
        var pos: i64 = e64_fx_get(k, 0);
        var kind: i64 = e64_fx_get(k, 1);
        var id: i64 = e64_fx_get(k, 2);
        var target: i64 = 0;

        if (kind == 1) {
            target = e64_lbl_get(id);
            e64_patch_u32(pos, target - (pos + 4));
        }
        if (kind == 2) {
            target = e64_func_get(id);
            e64_patch_u32(pos, target - (pos + 4));
        }
        if (kind == 3) {
            target = e64_rt_off[id];
            e64_patch_u32(pos, target - (pos + 4));
        }
        if (kind == 4) {
            target = 4194304 + e64_str_get(id);
            e64_patch_u64(pos, target);
        }
        if (kind == 5) {
            e64_patch_u64(pos, bss_vaddr + id);
        }
        if (kind == 6) {
            target = e64_epi_get(id);
            e64_patch_u32(pos, target - (pos + 4));
        }
        k = k + 1;
    }
    return;
}

function elf64_x64_run(): i64 {
    if (g_state[24] != 1) {
        return 1;
    }
    e64_state[0] = 0;
    e64_state[1] = 0;
    e64_state[2] = 0;
    e64_state[3] = 0;
    e64_fx_cnt[0] = 0;

    var fc: i64 = g_state[9];
    var i: i64 = 0;
    while (i < fc) {
        e64_func_put(i, 0);
        e64_epi_put(i, 0);
        i = i + 1;
    }

    e64_layout_bss();
    e64_emit_headers();
    e64_emit_start();

    i = 0;
    while (i < fc) {
        e64_emit_func(i);
        i = i + 1;
    }

    e64_emit_rt_helpers();
    e64_emit_rodata();
    e64_patch_all();

    if (e64_state[3] != 0) {
        return 1;
    }
    g_state[25] = e64_state[0];
    return 0;
}
