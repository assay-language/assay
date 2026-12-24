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

var source_buf: array[u8, 1048576] = [0; 1048576];
var out_asm_buf: array[u8, 8388608] = [0; 8388608];
var scratch_buf: array[u8, 512] = [0; 512];
var call_matrix: array[u8, 65536] = [0; 65536];

// Tokens: 131072 entries x 4 i64 (kind, line|col, off|len, val)
var tokens_buf: array[i64, 524288] = [0; 524288];

// AST nodes: 65536 entries x 8 i64 (kind, type, line, col, len, c0|c1, c2|next, val/extra)
var ast_buf: array[i64, 524288] = [0; 524288];

// Symbols: 8192 entries x 8 i64 (kind, type, slot, scope, func, flags, noff|nlen, arrlen|ast)
var sym_buf: array[i64, 65536] = [0; 65536];

// Type table: 65536 entries x 4 i64 (type, is_const_var, is_const_expr, const_val)
var type_buf: array[i64, 262144] = [0; 262144];

// Functions: 256 entries x 8 i64
var func_buf: array[i64, 2048] = [0; 2048];

// Flat IR: 131072 entries x 4 i64 (op|type, dst|src1, src2|line, imm)
var ir_buf: array[i64, 524288] = [0; 524288];

// Memory report: 64 entries x 8 i64
var mem_report_buf: array[i64, 2048] = [0; 2048];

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

    i = 0;
    while (i < 65536) {
        call_matrix[i] = 0;
        i = i + 1;
    }
    i = 0;
    while (i < 2048) {
        mem_report_buf[i] = 0;
        i = i + 1;
    }
    return;
}

function mem_eq_src(a_off: i64, b_off: i64, n: i64): bool {
    var i: i64 = 0;
    while (i < n) {
        if (source_buf[a_off + i] != source_buf[b_off + i]) {
            return false;
        }
        i = i + 1;
    }
    return true;
}
