// Assay v0.2 Self-Hosted Compiler — Stage 11: Static .bss Arenas & Shared State
// Zero libc, zero malloc — all arenas are top-level static arrays initialized to 0.
//
// g_state slot layout (array[i64, 64]):
//   0  source_len        1  in_arg_idx        2  out_arg_idx
//   3  flag_dump_ir      4  flag_tamper_ir    5  tokens_count
//   6  ast_count         7  ast_root (-1)     8  sym_count
//   9  func_count       10  main_func_id(-1) 11  ir_count
//  12  err_count        13  err_overflow     14  warn_count
//  15  warn_overflow    16  id1_val          17  id2_val
//  18  id3_val          19  stage1_status    20  stage2_status
//  21  stage3_status    22  stage4_status    23  stage5_status
//  24  verdict_ok       25  out_asm_len      26  sarr_count
//  27  static_bss_bytes 28  cur_func_id      29  cur_scope_depth
//  30  cur_slot_cnt     31  cur_label_cnt    32  tok_pos
//  33  out_fd           34  ansi_enabled

var g_state: array[i64, 64] = [0; 64];

var scratch_buf: array[u8, 512] = [0; 512];

// Diagnostics: 16 errors + 16 warnings, each 8 i64
var err_buf: array[i64, 128] = [0; 128];
var warn_buf: array[i64, 128] = [0; 128];

function mem_reset(): void {
    var i: i64 = 0;
    while (i < 64) {
        g_state[i] = 0;
        i = i + 1;
    }
    g_state[7] = 0 - 1;
    g_state[10] = 0 - 1;
    g_state[34] = 1;
    return;
}

// Dynamic mmap-backed growable byte buffers (g_state[43..46]):
//   43  src_ptr    44  src_cap
//   45  out_ptr    46  out_cap
function arena_grow_u8(old_ptr: i64, old_cap: i64, new_cap: i64): i64 {
    var np: i64 = mmap(0, new_cap, 3, 34, 0 - 1, 0);
    if (np < 0) {
        return 0;
    }
    if (old_ptr != 0) {
        var i: i64 = 0;
        while (i < old_cap) {
            store_u8(np + i, load_u8(old_ptr + i));
            i = i + 1;
        }
        var rc: i64 = munmap(old_ptr, old_cap);
        if (rc < 0) {
            return np;
        }
    }
    return np;
}

function src_get_u8(idx: i64): u8 {
    return load_u8(g_state[43] + idx);
}

function src_set_u8(idx: i64, b: u8): bool {
    var cap: i64 = g_state[44];
    if (idx >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 65536) { ncap = 65536; }
        while (idx >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(g_state[43], cap, ncap);
        if (np == 0) { return false; }
        g_state[43] = np;
        g_state[44] = ncap;
    }
    store_u8(g_state[43] + idx, b);
    return true;
}

function out_get_u8(idx: i64): u8 {
    return load_u8(g_state[45] + idx);
}

function out_set_u8(idx: i64, b: u8): bool {
    var cap: i64 = g_state[46];
    if (idx >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 262144) { ncap = 262144; }
        while (idx >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(g_state[45], cap, ncap);
        if (np == 0) { return false; }
        g_state[45] = np;
        g_state[46] = ncap;
    }
    store_u8(g_state[45] + idx, b);
    return true;
}

// Dynamic mmap-backed growable i64 buffers (g_state[47..52]):
//   47  tok_ptr    48  tok_cap  (in i64 slots)
//   49  ast_ptr    50  ast_cap  (in i64 slots)
//   51  ir_ptr     52  ir_cap   (in i64 slots)
function tok_get(idx: i64): i64 {
    return load_i64(g_state[47] + idx * 8);
}

function tok_set(idx: i64, v: i64): bool {
    var cap: i64 = g_state[48];
    if (idx >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 16384) { ncap = 16384; }
        while (idx >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(g_state[47], cap * 8, ncap * 8);
        if (np == 0) { return false; }
        g_state[47] = np;
        g_state[48] = ncap;
    }
    store_i64(g_state[47] + idx * 8, v);
    return true;
}

function ast_get(idx: i64): i64 {
    return load_i64(g_state[49] + idx * 8);
}

function ast_set(idx: i64, v: i64): bool {
    var cap: i64 = g_state[50];
    if (idx >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 16384) { ncap = 16384; }
        while (idx >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(g_state[49], cap * 8, ncap * 8);
        if (np == 0) { return false; }
        g_state[49] = np;
        g_state[50] = ncap;
    }
    store_i64(g_state[49] + idx * 8, v);
    return true;
}

function ir_get(idx: i64): i64 {
    return load_i64(g_state[51] + idx * 8);
}

function ir_set(idx: i64, v: i64): bool {
    var cap: i64 = g_state[52];
    if (idx >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 16384) { ncap = 16384; }
        while (idx >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(g_state[51], cap * 8, ncap * 8);
        if (np == 0) { return false; }
        g_state[51] = np;
        g_state[52] = ncap;
    }
    store_i64(g_state[51] + idx * 8, v);
    return true;
}

// Dynamic mmap-backed growable i64 buffers (g_state[53..60]):
//   53  type_ptr   54  type_cap (in i64 slots)
//   55  sym_ptr    56  sym_cap  (in i64 slots)
//   57  func_ptr   58  func_cap (in i64 slots)
//   59  mrep_ptr   60  mrep_cap (in i64 slots)
function type_get(idx: i64): i64 {
    return load_i64(g_state[53] + idx * 8);
}

function type_set(idx: i64, v: i64): bool {
    var cap: i64 = g_state[54];
    if (idx >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 16384) { ncap = 16384; }
        while (idx >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(g_state[53], cap * 8, ncap * 8);
        if (np == 0) { return false; }
        g_state[53] = np;
        g_state[54] = ncap;
    }
    store_i64(g_state[53] + idx * 8, v);
    return true;
}

function sym_get(idx: i64): i64 {
    return load_i64(g_state[55] + idx * 8);
}

function sym_set(idx: i64, v: i64): bool {
    var cap: i64 = g_state[56];
    if (idx >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 8192) { ncap = 8192; }
        while (idx >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(g_state[55], cap * 8, ncap * 8);
        if (np == 0) { return false; }
        g_state[55] = np;
        g_state[56] = ncap;
    }
    store_i64(g_state[55] + idx * 8, v);
    return true;
}

function func_get(idx: i64): i64 {
    return load_i64(g_state[57] + idx * 8);
}

function func_set(idx: i64, v: i64): bool {
    var cap: i64 = g_state[58];
    if (idx >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 2048) { ncap = 2048; }
        while (idx >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(g_state[57], cap * 8, ncap * 8);
        if (np == 0) { return false; }
        g_state[57] = np;
        g_state[58] = ncap;
    }
    store_i64(g_state[57] + idx * 8, v);
    return true;
}

function mrep_get(idx: i64): i64 {
    return load_i64(g_state[59] + idx * 8);
}

function mrep_set(idx: i64, v: i64): bool {
    var cap: i64 = g_state[60];
    if (idx >= cap) {
        var ncap: i64 = cap * 2;
        if (ncap < 2048) { ncap = 2048; }
        while (idx >= ncap) { ncap = ncap * 2; }
        var np: i64 = arena_grow_u8(g_state[59], cap * 8, ncap * 8);
        if (np == 0) { return false; }
        g_state[59] = np;
        g_state[60] = ncap;
    }
    store_i64(g_state[59] + idx * 8, v);
    return true;
}

function mem_eq_src(a_off: i64, b_off: i64, n: i64): bool {
    var i: i64 = 0;
    while (i < n) {
        if (src_get_u8(a_off + i) != src_get_u8(b_off + i)) {
            return false;
        }
        i = i + 1;
    }
    return true;
}
