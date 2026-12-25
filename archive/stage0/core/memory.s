# Assay Stage-0: Static .bss Memory Arenas & Shared Compiler State
# Zero libc, zero malloc — all record sizes match docs/STAGE0.md.

.section .text

.globl memory_reset
.globl source_buf, source_len, in_path_ptr, out_path_ptr
.globl flag_dump_ir, flag_tamper_ir
.globl tokens_buf, tokens_count
.globl ast_buf, ast_count, ast_root
.globl sym_buf, sym_count
.globl type_buf
.globl func_buf, func_count, main_func_id
.globl ir_buf, ir_count
.globl mem_report_buf, call_matrix
.globl err_buf, err_count, err_overflow
.globl warn_buf, warn_count, warn_overflow
.globl id1_val, id2_val, id3_val
.globl stage1_status, stage2_status, stage3_status, stage4_status, stage5_status
.globl verdict_ok
.globl out_asm_buf, out_asm_len
.globl io_scratch_buf

# ---------------------------------------------------------------------------
# Record & buffer size constants (docs/STAGE0.md §4-5)
# ---------------------------------------------------------------------------
.equ SOURCE_CAP,      1048576
.equ TOKENS_CAP,      131072
.equ TOKEN_SIZE,      32
.equ AST_CAP,         65536
.equ AST_SIZE,        64
.equ SYM_CAP,         8192
.equ SYM_SIZE,        64
.equ TYPE_CAP,        65536
.equ TYPE_ENTRY_SIZE, 32
.equ FUNC_CAP,        256
.equ FUNC_SIZE,       64
.equ IR_CAP,          131072
.equ IR_SIZE,         32
.equ MEM_REPORT_SIZE, 64
.equ CALL_MATRIX_SZ,  65536
.equ MAX_ERRORS,      16
.equ MAX_WARNINGS,    16
.equ DIAG_SIZE,       64
.equ OUT_ASM_CAP,     8388608
.equ SCRATCH_CAP,     256

# memory_reset() -> void
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdi
memory_reset:
    xorl %eax, %eax
    movq %rax, source_len(%rip)
    movq %rax, in_path_ptr(%rip)
    movq %rax, out_path_ptr(%rip)
    movl %eax, flag_dump_ir(%rip)
    movl %eax, flag_tamper_ir(%rip)

    movl %eax, tokens_count(%rip)
    movl %eax, ast_count(%rip)
    movl $-1,  ast_root(%rip)
    movl %eax, sym_count(%rip)
    movl %eax, func_count(%rip)
    movl $-1,  main_func_id(%rip)
    movl %eax, ir_count(%rip)

    movl %eax, err_count(%rip)
    movl %eax, err_overflow(%rip)
    movl %eax, warn_count(%rip)
    movl %eax, warn_overflow(%rip)

    movq %rax, id1_val(%rip)
    movq %rax, id2_val(%rip)
    movq %rax, id3_val(%rip)

    movl %eax, stage1_status(%rip)
    movl %eax, stage2_status(%rip)
    movl %eax, stage3_status(%rip)
    movl %eax, stage4_status(%rip)
    movl %eax, stage5_status(%rip)
    movl %eax, verdict_ok(%rip)
    movq %rax, out_asm_len(%rip)

    # Zero call_matrix (4096 bytes) and mem_report_buf (4096 bytes)
    leaq call_matrix(%rip), %rdi
    movl $(CALL_MATRIX_SZ / 8), %ecx
    rep stosq

    leaq mem_report_buf(%rip), %rdi
    movl $((FUNC_CAP * MEM_REPORT_SIZE) / 8), %ecx
    rep stosq
    ret

# ---------------------------------------------------------------------------
# .bss static arenas
# ---------------------------------------------------------------------------
.section .bss
.align 16

source_buf:       .space SOURCE_CAP
source_len:       .space 8
in_path_ptr:      .space 8
out_path_ptr:     .space 8
flag_dump_ir:     .space 4
flag_tamper_ir:   .space 4

.align 16
tokens_buf:       .space TOKENS_CAP * TOKEN_SIZE
tokens_count:     .space 4
.align 16
ast_buf:          .space AST_CAP * AST_SIZE
ast_count:        .space 4
ast_root:         .space 4
.align 16
sym_buf:          .space SYM_CAP * SYM_SIZE
sym_count:        .space 4
.align 16
type_buf:         .space TYPE_CAP * TYPE_ENTRY_SIZE
.align 16
func_buf:         .space FUNC_CAP * FUNC_SIZE
func_count:       .space 4
main_func_id:     .space 4
.align 16
ir_buf:           .space IR_CAP * IR_SIZE
ir_count:         .space 4
.align 16
mem_report_buf:   .space FUNC_CAP * MEM_REPORT_SIZE
call_matrix:      .space CALL_MATRIX_SZ

.align 16
err_buf:          .space MAX_ERRORS * DIAG_SIZE
err_count:        .space 4
err_overflow:     .space 4
warn_buf:         .space MAX_WARNINGS * DIAG_SIZE
warn_count:       .space 4
warn_overflow:    .space 4

.align 16
id1_val:          .space 8
id2_val:          .space 8
id3_val:          .space 8
stage1_status:    .space 4
stage2_status:    .space 4
stage3_status:    .space 4
stage4_status:    .space 4
stage5_status:    .space 4
verdict_ok:       .space 4

.align 16
out_asm_buf:      .space OUT_ASM_CAP
out_asm_len:      .space 8

.align 16
io_scratch_buf:   .space SCRATCH_CAP

.section .note.GNU-stack,"",@progbits
