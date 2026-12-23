# Assay Stage-0: Stage 4 — MEMORY CHECKER
# Matches docs/SPEC.md §5 and docs/STAGE0.md §5, §7.
# Reads: func_buf, ir_buf, sym_buf, id2_val (never mutates earlier stages).
# Writes: mem_report_buf, call_matrix, id3_val, stage4_status (plus W301 warnings).
# Returns: 0 = PASS, 4 = E3xx rejected.

.section .text

.globl memory_checker_run

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
.equ DIAG_MEM,        3
.equ STAGE_PASS,      1
.equ STAGE_FAIL,      2

.equ TYPE_I64,        1
.equ TYPE_U8,         2
.equ TYPE_BOOL,       3

.equ FUNC_CAP,        256
.equ FUNC_SIZE,       64
.equ IR_SIZE,         32
.equ SYM_SIZE,        64
.equ MEM_REP_SIZE,    64
.equ MAX_FRAME_BYTES, 65536
.equ MAX_TRACK_SLOTS, 1024

# Symbol offsets (64 B)
.equ SY_KIND,         0
.equ SY_TYPE,         4
.equ SY_FUNC,         12
.equ SY_FLAGS,        20
.equ SY_LINE,         32
.equ SY_COL,          36
.equ SY_LEN,          40
.equ SY_ARRLEN,       48
.equ SYM_FUNC,        4
.equ SYM_ARRAY,       5
.equ SYM_STATIC_ARRAY,6
.equ SYM_FLAG_READ,   1

# FuncEntry offsets (64 B)
.equ FN_FRAME_SLOTS,  12
.equ FN_FRAME_BYTES,  16
.equ FN_IR_START,     20
.equ FN_IR_COUNT,     24

# MemReport offsets (64 B)
.equ MR_ALLOC,        0
.equ MR_USED,         4
.equ MR_PAD,          8
.equ MR_UNUSED,       12
.equ MR_RECURSIVE,    16

# IROp offsets (32 B)
.equ IR_OP,           0
.equ IR_TYPE,         4
.equ IR_DST,          8
.equ IR_SRC1,         12
.equ IR_SRC2,         16
.equ IR_LINE,         20
.equ IR_IMM,          24

.equ OP_FUNC_BEGIN,   1
.equ OP_FUNC_END,     2
.equ OP_LABEL,        3
.equ OP_CONST,        4
.equ OP_COPY,         5
.equ OP_ADD,          6
.equ OP_SUB,          7
.equ OP_MUL,          8
.equ OP_DIV,          9
.equ OP_MOD,          10
.equ OP_NEG,          11
.equ OP_EQ,           12
.equ OP_NE,           13
.equ OP_LT,           14
.equ OP_LE,           15
.equ OP_GT,           16
.equ OP_GE,           17
.equ OP_NOT,          18
.equ OP_JMP,          19
.equ OP_JZ,           20
.equ OP_ARG,          21
.equ OP_CALL,         22
.equ OP_RET,          23
.equ OP_WRITE,        24
.equ OP_BAND,         25
.equ OP_BOR,          26
.equ OP_BXOR,         27
.equ OP_BNOT,         28
.equ OP_SHL,          29
.equ OP_SHR,          30
.equ OP_ARR_INIT,     31
.equ OP_ARR_LOAD,     32
.equ OP_ARR_STORE,    33
.equ OP_SARR_LOAD,    34
.equ OP_SARR_STORE,   35
.equ OP_ARG_COUNT,    36
.equ OP_ARG_LEN,      37
.equ OP_ARG_BYTE,     38
.equ OP_FILE_OPEN_R,  39
.equ OP_FILE_OPEN_W,  40
.equ OP_FILE_READ,    41
.equ OP_FILE_WRITE,   42
.equ OP_FILE_CLOSE,   43
.equ OP_WRITE_BYTE,   44

# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

# memory_checker_run() -> eax = 0 (PASS), 4 (E3xx rejected)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
memory_checker_run:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp               # 6 pushes (48) + 24 + ret (8) = 80 (16-aligned)

    movl err_count(%rip), %ebx   # snapshot starting error count

    # Zero call_matrix & mem_report_buf
    leaq call_matrix(%rip), %rdi
    movl $(FUNC_CAP * FUNC_CAP / 8), %ecx
    xorl %eax, %eax
    rep stosq

    leaq mem_report_buf(%rip), %rdi
    movl $((FUNC_CAP * MEM_REP_SIZE) / 8), %ecx
    rep stosq

    # 1. Per-function byte accounting + frame cap + IR scan
    xorl %r12d, %r12d            # func_id
    movl func_count(%rip), %r13d
.Lmc_fn_loop:
    cmpl %r13d, %r12d
    jae .Lmc_warns

    imull $FUNC_SIZE, %r12d, %eax
    leaq func_buf(%rip), %r14
    addq %rax, %r14              # FuncEntry*

    imull $MEM_REP_SIZE, %r12d, %eax
    leaq mem_report_buf(%rip), %r15
    addq %rax, %r15              # MemReport*

    # alloc_bytes & frame cap (E304)
    movl FN_FRAME_BYTES(%r14), %eax
    movl %eax, MR_ALLOC(%r15)
    cmpl $MAX_FRAME_BYTES, %eax
    jbe .Lmc_scan_ir
    movl $304, %edi
    movl $DIAG_MEM, %esi
    movl $1, %edx
    movl $1, %ecx
    movl $1, %r8d
    xorq %r9, %r9
    call diag_add_error

.Lmc_scan_ir:
    call mc_clear_consts
    movl FN_FRAME_SLOTS(%r14), %ebp
    movl FN_IR_START(%r14), %eax
    movl %eax, 0(%rsp)           # cur ir idx
    addl FN_IR_COUNT(%r14), %eax
    movl %eax, 4(%rsp)           # end ir idx

.Lmc_ir_loop:
    movl 0(%rsp), %eax
    cmpl 4(%rsp), %eax
    jae .Lmc_fn_next
    imull $IR_SIZE, %eax, %eax
    leaq ir_buf(%rip), %rcx
    addq %rax, %rcx              # IROp*
    movq %rcx, 8(%rsp)

    movl IR_OP(%rcx), %eax
    cmpl $OP_FUNC_BEGIN, %eax; je .Lmc_ir_clr
    cmpl $OP_LABEL,      %eax; je .Lmc_ir_clr
    cmpl $OP_JMP,        %eax; je .Lmc_ir_clr
    cmpl $OP_JZ,         %eax; je .Lmc_ir_jz
    cmpl $OP_CONST,      %eax; je .Lmc_ir_const
    cmpl $OP_COPY,       %eax; je .Lmc_ir_copy
    cmpl $OP_NEG,        %eax; je .Lmc_ir_neg
    cmpl $OP_BNOT,       %eax; je .Lmc_ir_bnot
    cmpl $OP_ADD,        %eax; je .Lmc_ir_bin
    cmpl $OP_SUB,        %eax; je .Lmc_ir_bin
    cmpl $OP_MUL,        %eax; je .Lmc_ir_bin
    cmpl $OP_BAND,       %eax; je .Lmc_ir_bin
    cmpl $OP_BOR,        %eax; je .Lmc_ir_bin
    cmpl $OP_BXOR,       %eax; je .Lmc_ir_bin
    cmpl $OP_SHL,        %eax; je .Lmc_ir_bin
    cmpl $OP_SHR,        %eax; je .Lmc_ir_bin
    cmpl $OP_DIV,        %eax; je .Lmc_ir_divmod
    cmpl $OP_MOD,        %eax; je .Lmc_ir_divmod
    cmpl $OP_CALL,       %eax; je .Lmc_ir_call
    cmpl $OP_ARG,        %eax; je .Lmc_ir_arg
    cmpl $OP_RET,        %eax; je .Lmc_ir_ret
    cmpl $OP_WRITE,      %eax; je .Lmc_ir_write
    cmpl $OP_NOT,        %eax; je .Lmc_ir_not
    cmpl $OP_ARR_INIT,   %eax; je .Lmc_ir_arr_st
    cmpl $OP_ARR_STORE,  %eax; je .Lmc_ir_arr_st
    cmpl $OP_ARR_LOAD,   %eax; je .Lmc_ir_arr_ld
    cmpl $OP_SARR_LOAD,  %eax; je .Lmc_ir_sarr_ld
    cmpl $OP_SARR_STORE, %eax; je .Lmc_ir_sarr_st
    cmpl $OP_ARG_COUNT,  %eax; je .Lmc_ir_arg0
    cmpl $OP_ARG_LEN,    %eax; je .Lmc_ir_arg1
    cmpl $OP_FILE_OPEN_R,%eax; je .Lmc_ir_arg1
    cmpl $OP_FILE_OPEN_W,%eax; je .Lmc_ir_arg1
    cmpl $OP_FILE_READ,  %eax; je .Lmc_ir_arg1
    cmpl $OP_FILE_CLOSE, %eax; je .Lmc_ir_arg1
    cmpl $OP_ARG_BYTE,   %eax; je .Lmc_ir_arg2
    cmpl $OP_FILE_WRITE, %eax; je .Lmc_ir_arg2
    cmpl $OP_WRITE_BYTE, %eax; je .Lmc_ir_write
    # Comparisons (OP_EQ..OP_GE): validate dst, src1, src2 and clear dst const
    cmpl $OP_EQ, %eax
    jb .Lmc_ir_next
    cmpl $OP_GE, %eax
    ja .Lmc_ir_next
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi; call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_clr:
    call mc_clear_consts
    jmp .Lmc_ir_next

.Lmc_ir_jz:
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    call mc_clear_consts
    jmp .Lmc_ir_next

.Lmc_ir_const:
    movl IR_DST(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi
    movq IR_IMM(%rcx), %rsi
    call mc_slot_set_const
    jmp .Lmc_ir_next

.Lmc_ir_copy:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi
    call mc_slot_get_const
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi
    testl %eax, %eax
    jz .Lmc_copy_clr
    movq %rdx, %rsi
    call mc_slot_set_const
    jmp .Lmc_ir_next
.Lmc_copy_clr:
    call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_neg:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi
    call mc_slot_get_const
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi
    testl %eax, %eax
    jz .Lmc_neg_clr
    negq %rdx
    movq %rdx, %rsi
    call mc_slot_set_const
    jmp .Lmc_ir_next
.Lmc_neg_clr:
    call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_bnot:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi
    call mc_slot_get_const
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi
    testl %eax, %eax
    jz .Lmc_bnot_clr
    notq %rdx
    cmpl $TYPE_U8, IR_TYPE(%rcx)
    jne .Lmc_bnot_set
    andq $0xff, %rdx
.Lmc_bnot_set:
    movq %rdx, %rsi
    call mc_slot_set_const
    jmp .Lmc_ir_next
.Lmc_bnot_clr:
    call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_not:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi
    call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_bin:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi
    call mc_slot_get_const
    testl %eax, %eax
    jz .Lmc_bin_clr
    movq %rdx, 16(%rsp)          # lhs const
    movq 8(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi
    call mc_slot_get_const
    testl %eax, %eax
    jz .Lmc_bin_clr
    movq 16(%rsp), %rax          # lhs
    movq 8(%rsp), %rcx
    movl IR_OP(%rcx), %esi
    cmpl $OP_ADD,  %esi; je .Lmc_fadd
    cmpl $OP_SUB,  %esi; je .Lmc_fsub
    cmpl $OP_BAND, %esi; je .Lmc_fband
    cmpl $OP_BOR,  %esi; je .Lmc_fbor
    cmpl $OP_BXOR, %esi; je .Lmc_fbxor
    cmpl $OP_SHL,  %esi; je .Lmc_fshl
    cmpl $OP_SHR,  %esi; je .Lmc_fshr
    imulq %rdx, %rax
    jmp .Lmc_bin_set
.Lmc_fadd:  addq %rdx, %rax; jmp .Lmc_bin_set
.Lmc_fsub:  subq %rdx, %rax; jmp .Lmc_bin_set
.Lmc_fband: andq %rdx, %rax; jmp .Lmc_bin_set
.Lmc_fbor:  orq  %rdx, %rax; jmp .Lmc_bin_set
.Lmc_fbxor: xorq %rdx, %rax; jmp .Lmc_bin_set
.Lmc_fshl:  movq %rcx, %rsi; movq %rdx, %rcx; shlq %cl, %rax; movq %rsi, %rcx; jmp .Lmc_bin_set
.Lmc_fshr:  movq %rcx, %rsi; movq %rdx, %rcx; shrq %cl, %rax; movq %rsi, %rcx
.Lmc_bin_set:
    cmpl $TYPE_U8, IR_TYPE(%rcx)
    jne .Lmc_bin_store
    andq $0xff, %rax
.Lmc_bin_store:
    movl IR_DST(%rcx), %edi
    movq %rax, %rsi
    call mc_slot_set_const
    jmp .Lmc_ir_next
.Lmc_bin_clr:
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi
    call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_divmod:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    # Check constant divisor == 0 -> E301 (div) or E302 (mod)!
    movq 8(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi
    call mc_slot_get_const
    testl %eax, %eax
    jz .Lmc_dm_clr
    testq %rdx, %rdx
    jnz .Lmc_dm_fold
    movq 8(%rsp), %rcx
    movl $301, %edi
    cmpl $OP_MOD, IR_OP(%rcx)
    jne .Lmc_dm_emit
    movl $302, %edi
.Lmc_dm_emit:
    movl IR_LINE(%rcx), %edi
    movl $'/', %esi
    cmpl $OP_MOD, IR_OP(%rcx)
    jne .Lmc_dm_col
    movl $'%', %esi
.Lmc_dm_col:
    call mc_find_op_col         # eax = 1-based col of '/' or '%'
    movl %eax, %ecx
    movq 8(%rsp), %rcx
    movl $301, %edi
    cmpl $OP_MOD, IR_OP(%rcx)
    jne .Lmc_dm_code_ok
    movl $302, %edi
.Lmc_dm_code_ok:
    movl $DIAG_MEM, %esi
    movl IR_LINE(%rcx), %edx
    movl %eax, %ecx
    movl $1, %r8d
    leaq det_div_zero(%rip), %r9
    call diag_add_error
    jmp .Lmc_dm_clr
.Lmc_dm_fold:
    movq %rdx, 16(%rsp)          # rhs non-zero const
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi
    call mc_slot_get_const
    testl %eax, %eax
    jz .Lmc_dm_clr
    movq %rdx, %rax
    movq 16(%rsp), %r9
    cqto
    idivq %r9
    movq 8(%rsp), %rcx
    movq %rax, %rsi
    cmpl $OP_MOD, IR_OP(%rcx)
    jne .Lmc_dm_set
    movq %rdx, %rsi
.Lmc_dm_set:
    movl IR_DST(%rcx), %edi
    call mc_slot_set_const
    jmp .Lmc_ir_next
.Lmc_dm_clr:
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi
    call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_call:
    # dst == -1 allowed for void; otherwise verify slot
    cmpl $0, IR_DST(%rcx)
    jl .Lmc_call_mat
    movl IR_DST(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi; call mc_slot_clear_const
.Lmc_call_mat:
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %eax     # callee func_id
    cmpl $FUNC_CAP, %eax
    jae .Lmc_ir_next
    movl %r12d, %edx             # caller func_id
    imull $FUNC_CAP, %edx, %edx
    addl %eax, %edx
    leaq call_matrix(%rip), %rsi
    movb $1, (%rsi, %rdx, 1)
    jmp .Lmc_ir_next

.Lmc_ir_arg:
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    jmp .Lmc_ir_next

.Lmc_ir_ret:
    cmpl $0, IR_SRC1(%rcx)
    jl .Lmc_ir_next
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    jmp .Lmc_ir_next

.Lmc_ir_write:
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    jmp .Lmc_ir_next

.Lmc_ir_arr_st:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    call mc_check_arr_bounds
    jmp .Lmc_ir_next

.Lmc_ir_arr_ld:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    call mc_check_arr_bounds
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi; call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_sarr_ld:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    call mc_check_arr_bounds
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi; call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_sarr_st:
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    call mc_check_arr_bounds
    jmp .Lmc_ir_next

.Lmc_ir_arg0:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi; call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_arg1:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi; call mc_slot_clear_const
    jmp .Lmc_ir_next

.Lmc_ir_arg2:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call mc_check_slot
    movq 8(%rsp), %rcx
    movl IR_DST(%rcx), %edi; call mc_slot_clear_const

.Lmc_ir_next:
    incl 0(%rsp)
    jmp .Lmc_ir_loop

.Lmc_fn_next:
    incl %r12d
    jmp .Lmc_fn_loop

# 2. Scan sym_buf for used_bytes & W301 unused variable warnings
.Lmc_warns:
    xorl %r12d, %r12d
    movl sym_count(%rip), %r13d
.Lmc_sym_loop:
    cmpl %r13d, %r12d
    jae .Lmc_recursion
    imull $SYM_SIZE, %r12d, %eax
    leaq sym_buf(%rip), %r14
    addq %rax, %r14
    cmpl $SYM_FUNC, SY_KIND(%r14)
    je .Lmc_sym_next
    cmpl $SYM_STATIC_ARRAY, SY_KIND(%r14)
    je .Lmc_sym_next
    movl SY_FUNC(%r14), %eax
    cmpl func_count(%rip), %eax
    jae .Lmc_sym_next
    imull $MEM_REP_SIZE, %eax, %eax
    leaq mem_report_buf(%rip), %r15
    addq %rax, %r15

    testl $SYM_FLAG_READ, SY_FLAGS(%r14)
    jnz .Lmc_sym_used
    # Unused variable/param -> W301 (non-blocking)
    incl MR_UNUSED(%r15)
    movl $301, %edi
    movl $DIAG_MEM, %esi
    movl SY_LINE(%r14), %edx
    movl SY_COL(%r14), %ecx
    movl SY_LEN(%r14), %r8d
    xorq %r9, %r9
    call diag_add_warning
    jmp .Lmc_sym_next
.Lmc_sym_used:
    movl SY_TYPE(%r14), %eax
    movl $8, %ecx
    cmpl $TYPE_I64, %eax
    je .Lmc_chk_arr_used
    movl $1, %ecx
.Lmc_chk_arr_used:
    cmpl $SYM_ARRAY, SY_KIND(%r14)
    jne .Lmc_add_used
    imull SY_ARRLEN(%r14), %ecx
.Lmc_add_used:
    addl %ecx, MR_USED(%r15)
.Lmc_sym_next:
    incl %r12d
    jmp .Lmc_sym_loop

# 3. Compute pad_bytes & transitive closure (Floyd-Warshall) for recursion
.Lmc_recursion:
    movl func_count(%rip), %r13d
    # pad_bytes = alloc_bytes - used_bytes (clamped >= 0)
    xorl %r12d, %r12d
.Lmc_pad_loop:
    cmpl %r13d, %r12d
    jae .Lmc_fw_start
    imull $MEM_REP_SIZE, %r12d, %eax
    leaq mem_report_buf(%rip), %r15
    addq %rax, %r15
    movl MR_ALLOC(%r15), %eax
    subl MR_USED(%r15), %eax
    jns .Lmc_pad_set
    xorl %eax, %eax
.Lmc_pad_set:
    movl %eax, MR_PAD(%r15)
    incl %r12d
    jmp .Lmc_pad_loop

.Lmc_fw_start:
    leaq call_matrix(%rip), %r14
    xorl %r8d, %r8d              # k
.Lmc_fw_k:
    cmpl %r13d, %r8d
    jae .Lmc_fw_mark
    xorl %r9d, %r9d              # i
.Lmc_fw_i:
    cmpl %r13d, %r9d
    jae .Lmc_fw_k_next
    movl %r9d, %eax
    imull $FUNC_CAP, %eax, %eax
    addl %r8d, %eax
    cmpb $0, (%r14, %rax, 1)
    je .Lmc_fw_i_next
    xorl %r10d, %r10d            # j
.Lmc_fw_j:
    cmpl %r13d, %r10d
    jae .Lmc_fw_i_next
    movl %r8d, %eax
    imull $FUNC_CAP, %eax, %eax
    addl %r10d, %eax
    cmpb $0, (%r14, %rax, 1)
    je .Lmc_fw_j_next
    movl %r9d, %eax
    imull $FUNC_CAP, %eax, %eax
    addl %r10d, %eax
    movb $1, (%r14, %rax, 1)
.Lmc_fw_j_next:
    incl %r10d
    jmp .Lmc_fw_j
.Lmc_fw_i_next:
    incl %r9d
    jmp .Lmc_fw_i
.Lmc_fw_k_next:
    incl %r8d
    jmp .Lmc_fw_k

.Lmc_fw_mark:
    xorl %r12d, %r12d
.Lmc_mark_loop:
    cmpl %r13d, %r12d
    jae .Lmc_check_errs
    movl %r12d, %eax
    imull $FUNC_CAP, %eax, %eax
    addl %r12d, %eax
    cmpb $0, (%r14, %rax, 1)
    je .Lmc_mark_next
    imull $MEM_REP_SIZE, %r12d, %eax
    leaq mem_report_buf(%rip), %r15
    movl $1, MR_RECURSIVE(%r15, %rax, 1)
.Lmc_mark_next:
    incl %r12d
    jmp .Lmc_mark_loop

# 4. Finalize ID3 if no E3xx errors
.Lmc_check_errs:
    cmpl %ebx, err_count(%rip)
    jne .Lmc_fail

    movq id2_val(%rip), %rdi
    leaq tag_mem_v1(%rip), %rsi
    call hash_cstr
    movq %rax, %rdi
    leaq ir_buf(%rip), %rsi
    movl ir_count(%rip), %edx
    imull $IR_SIZE, %edx, %edx
    call hash_bytes
    movq %rax, %rdi
    leaq mem_report_buf(%rip), %rsi
    movl func_count(%rip), %edx
    imull $MEM_REP_SIZE, %edx, %edx
    call hash_bytes
    movq %rax, id3_val(%rip)

    movl $STAGE_PASS, stage4_status(%rip)
    xorl %eax, %eax
    jmp .Lmc_ret

.Lmc_fail:
    movl $STAGE_FAIL, stage4_status(%rip)
    movl $4, %eax

.Lmc_ret:
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Slot bounds & constant-tracking helpers
# ---------------------------------------------------------------------------

# mc_check_slot(edi = slot, esi = frame_slots, edx = line)
mc_check_slot:
    cmpl $0, %edi
    jl .Lmcs_bad
    cmpl %esi, %edi
    jb .Lmcs_ok
.Lmcs_bad:
    movl $303, %edi
    movl $DIAG_MEM, %esi
    movl $1, %ecx
    movl $1, %r8d
    xorq %r9, %r9
    jmp diag_add_error
.Lmcs_ok:
    ret

mc_clear_consts:
    leaq mc_is_const(%rip), %rdi
    movl $(MAX_TRACK_SLOTS / 8), %ecx
    xorl %eax, %eax
    rep stosq
    ret

# mc_slot_set_const(edi = slot, rsi = val)
mc_slot_set_const:
    cmpl $MAX_TRACK_SLOTS, %edi
    jae .Lms_done
    leaq mc_is_const(%rip), %rax
    movb $1, (%rax, %rdi, 1)
    leaq mc_const_val(%rip), %rax
    movq %rsi, (%rax, %rdi, 8)
.Lms_done:
    ret

# mc_slot_clear_const(edi = slot)
mc_slot_clear_const:
    cmpl $MAX_TRACK_SLOTS, %edi
    jae .Lmsc_done
    leaq mc_is_const(%rip), %rax
    movb $0, (%rax, %rdi, 1)
.Lmsc_done:
    ret

# mc_slot_get_const(edi = slot) -> eax = 1/0, rdx = val
mc_slot_get_const:
    cmpl $MAX_TRACK_SLOTS, %edi
    jae .Lmsg_no
    leaq mc_is_const(%rip), %rax
    cmpb $0, (%rax, %rdi, 1)
    je .Lmsg_no
    leaq mc_const_val(%rip), %rax
    movq (%rax, %rdi, 8), %rdx
    movl $1, %eax
    ret
.Lmsg_no:
    xorl %eax, %eax
    xorl %edx, %edx
    ret

# mc_find_op_col(edi = target_line, sil = op_char) -> eax = 1-based col (fallback 1)
# Skips '//' line comments so '/' matches the division operator, not a comment.
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, r8, r9, r10, r11
mc_find_op_col:
    testl %edi, %edi
    jle .Lmfo_def
    leaq source_buf(%rip), %r8
    movq source_len(%rip), %r9
    xorl %ecx, %ecx              # byte offset
    movl $1, %r10d               # current line
.Lmfo_seek:
    cmpl %edi, %r10d
    je .Lmfo_scan_init
    cmpq %r9, %rcx
    jae .Lmfo_def
    cmpb $'\n', (%r8, %rcx, 1)
    jne .Lmfo_seek_adv
    incl %r10d
.Lmfo_seek_adv:
    incq %rcx
    jmp .Lmfo_seek
.Lmfo_scan_init:
    movl $1, %r11d               # 1-based col
.Lmfo_scan:
    cmpq %r9, %rcx
    jae .Lmfo_def
    movzbl (%r8, %rcx, 1), %eax
    cmpb $'\n', %al
    je .Lmfo_def
    cmpb $'\r', %al
    je .Lmfo_def
    # Stop at '//' comment start
    cmpb $'/', %al
    jne .Lmfo_chk
    movq %rcx, %rdx
    incq %rdx
    cmpq %r9, %rdx
    jae .Lmfo_chk
    cmpb $'/', (%r8, %rdx, 1)
    je .Lmfo_def
.Lmfo_chk:
    cmpb %sil, %al
    je .Lmfo_found
    incq %rcx
    incl %r11d
    jmp .Lmfo_scan
.Lmfo_found:
    movl %r11d, %eax
    ret
.Lmfo_def:
    movl $1, %eax
    ret

# mc_check_arr_bounds(rcx = IROp*) -> emits E305 if src1 is constant and outside [0, imm)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
mc_check_arr_bounds:
    pushq %rbx
    movq %rcx, %rbx
    movl IR_SRC1(%rbx), %edi
    call mc_slot_get_const
    testl %eax, %eax
    jz .Lmcab_ok
    testq %rdx, %rdx
    js .Lmcab_oob
    cmpq IR_IMM(%rbx), %rdx
    jl .Lmcab_ok
.Lmcab_oob:
    movl $305, %edi
    movl $DIAG_MEM, %esi
    movl IR_LINE(%rbx), %edx
    movl $1, %ecx
    movl $1, %r8d
    leaq det_arr_oob(%rip), %r9
    call diag_add_error
.Lmcab_ok:
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Internal state & strings
# ---------------------------------------------------------------------------
.section .bss
.align 8
mc_is_const:  .space MAX_TRACK_SLOTS
.align 8
mc_const_val: .space MAX_TRACK_SLOTS * 8

.section .rodata
tag_mem_v1:   .asciz "MEM_v1"
det_div_zero: .asciz "divisor evaluates to 0 at compile time"
det_arr_oob:  .asciz "index is outside array bounds [0..N-1]"

.section .note.GNU-stack,"",@progbits
