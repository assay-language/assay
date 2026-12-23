# Assay Stage-0: Stage 5 — FINAL VERDICT CHECKER
# Matches docs/SPEC.md §5-6 and docs/STAGE0.md §5, §7.
# Independently verifies:
#   1. All upstream stages (1..4) reported STAGE_PASS.
#   2. Chained FNV-1a IDs (ID1 -> ID2 -> ID3) match live buffers byte-for-byte.
#   3. Low-level IR invariants (opcodes, labels, slots, types, returns, frame cap).
# Sets: stage5_status, verdict_ok (1 only if APPROVED).
# Returns: 0 = APPROVED, 5 = E4xx REJECTED.

.section .text

.globl verdict_checker_run

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
.equ DIAG_VERDICT,    4
.equ STAGE_PASS,      1
.equ STAGE_FAIL,      2

.equ TYPE_VOID,       0
.equ TYPE_I64,        1
.equ TYPE_U8,         2
.equ TYPE_BOOL,       3

.equ AST_SIZE,        64
.equ TYPE_ENTRY_SIZE, 32
.equ FUNC_SIZE,       64
.equ IR_SIZE,         32
.equ MEM_REP_SIZE,    64
.equ MAX_FRAME_BYTES, 65536
.equ MAX_VC_LABELS,   1024

# FuncEntry offsets
.equ FN_RET,          4
.equ FN_FRAME_SLOTS,  12
.equ FN_FRAME_BYTES,  16
.equ FN_IR_START,     20
.equ FN_IR_COUNT,     24

# IROp offsets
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

# verdict_checker_run() -> eax = 0 (APPROVED), 5 (REJECTED)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
verdict_checker_run:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp               # 6 pushes (48) + 24 + ret (8) = 80 (16-aligned)

    movl $0, verdict_ok(%rip)
    movl err_count(%rip), %ebx   # snapshot starting errors

    # 1. Confirm upstream stages 1..4 all passed
    cmpl $STAGE_PASS, stage1_status(%rip); jne .Lvc_bad_chain
    cmpl $STAGE_PASS, stage2_status(%rip); jne .Lvc_bad_chain
    cmpl $STAGE_PASS, stage3_status(%rip); jne .Lvc_bad_chain
    cmpl $STAGE_PASS, stage4_status(%rip); jne .Lvc_bad_chain

    # Optional --test-tamper-ir hook (flips 1 byte inside ir_buf[0].imm)
    cmpl $0, flag_tamper_ir(%rip)
    je .Lvc_verify_ids
    cmpl $0, ir_count(%rip)
    je .Lvc_verify_ids
    leaq ir_buf(%rip), %rax
    xorb $0x01, IR_IMM(%rax)

.Lvc_verify_ids:
    # 2. Independently recompute ID1 -> ID2 -> ID3 from live buffers
    call hash_init
    movq %rax, %rdi
    leaq tag_code_v1(%rip), %rsi
    call hash_cstr
    movq %rax, %rdi
    leaq source_buf(%rip), %rsi
    movq source_len(%rip), %rdx
    call hash_bytes
    movq %rax, %rdi
    leaq ast_buf(%rip), %rsi
    movl ast_count(%rip), %edx
    imull $AST_SIZE, %edx, %edx
    call hash_bytes
    cmpq id1_val(%rip), %rax
    jne .Lvc_bad_chain

    movq %rax, %rdi
    leaq tag_type_v1(%rip), %rsi
    call hash_cstr
    movq %rax, %rdi
    leaq type_buf(%rip), %rsi
    movl ast_count(%rip), %edx
    imull $TYPE_ENTRY_SIZE, %edx, %edx
    call hash_bytes
    cmpq id2_val(%rip), %rax
    jne .Lvc_bad_chain

    movq %rax, %rdi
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
    cmpq id3_val(%rip), %rax
    je .Lvc_audit_ir

.Lvc_bad_chain:
    movl $401, %edi              # E401: stage ID chain mismatch / tampered
    movl $DIAG_VERDICT, %esi
    xorl %edx, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    xorq %r9, %r9
    call diag_add_error

    # If --test-tamper-ir fired, still skip noisy downstream checks if needed
    # (keep going for complete audit when chain fails only by non-tamper bug)
    cmpl $0, flag_tamper_ir(%rip)
    jne .Lvc_finish

.Lvc_audit_ir:
    # 3. Independent low-level IR invariant audit per function
    xorl %r12d, %r12d            # func_id
    movl func_count(%rip), %r13d
.Lvc_fn_loop:
    cmpl %r13d, %r12d
    jae .Lvc_finish

    imull $FUNC_SIZE, %r12d, %eax
    leaq func_buf(%rip), %r14
    addq %rax, %r14              # FuncEntry*

    # Frame cap check (E407)
    movl FN_FRAME_BYTES(%r14), %eax
    cmpl $MAX_FRAME_BYTES, %eax
    jbe .Lvc_collect_labels
    movl $407, %edi
    movl $DIAG_VERDICT, %esi
    movl $1, %edx
    movl $1, %ecx
    movl $1, %r8d
    xorq %r9, %r9
    call diag_add_error

.Lvc_collect_labels:
    # Zero local label bitmap
    leaq vc_labels(%rip), %rdi
    movl $(MAX_VC_LABELS / 8), %ecx
    xorl %eax, %eax
    rep stosq

    movl FN_IR_START(%r14), %r15d
    movl %r15d, %ebp
    addl FN_IR_COUNT(%r14), %ebp # end idx
    movl %r15d, 0(%rsp)          # save start idx
    movl %ebp,  4(%rsp)          # save end idx
    movl $0,    8(%rsp)          # has_ret = 0

    # Pass 1: collect all OP_LABEL definitions in this function
.Lvc_lbl_pass:
    cmpl %ebp, %r15d
    jae .Lvc_ir_pass
    imull $IR_SIZE, %r15d, %eax
    leaq ir_buf(%rip), %rcx
    addq %rax, %rcx
    cmpl $OP_LABEL, IR_OP(%rcx)
    jne .Lvc_lbl_next
    movl IR_DST(%rcx), %eax
    cmpl $MAX_VC_LABELS, %eax
    jae .Lvc_lbl_next
    leaq vc_labels(%rip), %rdx
    movb $1, (%rdx, %rax, 1)
.Lvc_lbl_next:
    incl %r15d
    jmp .Lvc_lbl_pass

    # Pass 2: verify every instruction in [start, end)
.Lvc_ir_pass:
    movl 0(%rsp), %r15d
    movl FN_FRAME_SLOTS(%r14), %ebp
.Lvc_op_loop:
    cmpl 4(%rsp), %r15d
    jae .Lvc_check_ret
    imull $IR_SIZE, %r15d, %eax
    leaq ir_buf(%rip), %rcx
    addq %rax, %rcx
    movq %rcx, 16(%rsp)          # IROp*

    movl IR_OP(%rcx), %eax
    # Opcode allowlist (E406)
    cmpl $OP_FUNC_BEGIN, %eax
    jb .Lvc_bad_op
    cmpl $OP_WRITE_BYTE, %eax
    ja .Lvc_bad_op

    # Jump target checks (E402)
    cmpl $OP_JMP, %eax
    je .Lvc_chk_jmp
    cmpl $OP_JZ, %eax
    je .Lvc_chk_jz

    # Slot & type checks
    cmpl $OP_CONST,      %eax; je .Lvc_chk_dst
    cmpl $OP_COPY,       %eax; je .Lvc_chk_un
    cmpl $OP_NEG,        %eax; je .Lvc_chk_num_un
    cmpl $OP_BNOT,       %eax; je .Lvc_chk_num_un
    cmpl $OP_NOT,        %eax; je .Lvc_chk_bool_un
    cmpl $OP_ARG,        %eax; je .Lvc_chk_arg
    cmpl $OP_CALL,       %eax; je .Lvc_chk_call
    cmpl $OP_RET,        %eax; je .Lvc_chk_ret_op
    cmpl $OP_WRITE,      %eax; je .Lvc_chk_write
    cmpl $OP_ARR_INIT,   %eax; je .Lvc_chk_arr3
    cmpl $OP_ARR_STORE,  %eax; je .Lvc_chk_arr3
    cmpl $OP_ARR_LOAD,   %eax; je .Lvc_chk_arr3
    cmpl $OP_SARR_LOAD,  %eax; je .Lvc_chk_sarr_ld
    cmpl $OP_SARR_STORE, %eax; je .Lvc_chk_sarr_st
    cmpl $OP_ARG_COUNT,  %eax; je .Lvc_chk_arg0
    cmpl $OP_ARG_LEN,    %eax; je .Lvc_chk_arg1
    cmpl $OP_FILE_OPEN_R,%eax; je .Lvc_chk_arg1
    cmpl $OP_FILE_OPEN_W,%eax; je .Lvc_chk_arg1
    cmpl $OP_FILE_READ,  %eax; je .Lvc_chk_arg1
    cmpl $OP_FILE_CLOSE, %eax; je .Lvc_chk_arg1
    cmpl $OP_ARG_BYTE,   %eax; je .Lvc_chk_arg2
    cmpl $OP_FILE_WRITE, %eax; je .Lvc_chk_arg2
    cmpl $OP_WRITE_BYTE, %eax; je .Lvc_chk_wbyte
    cmpl $OP_ADD, %eax
    jb .Lvc_op_next
    cmpl $OP_MOD, %eax
    jbe .Lvc_chk_num_bin
    cmpl $OP_EQ, %eax
    jb .Lvc_op_next
    cmpl $OP_GE, %eax
    jbe .Lvc_chk_cmp_bin
    cmpl $OP_BAND, %eax
    jb .Lvc_op_next
    cmpl $OP_SHR, %eax
    jbe .Lvc_chk_num_bin
    jmp .Lvc_op_next

.Lvc_bad_op:
    movl $406, %edi
    movl $DIAG_VERDICT, %esi
    movl IR_LINE(%rcx), %edx
    movl $1, %ecx
    movl $1, %r8d
    leaq det_bad_op(%rip), %r9
    call diag_add_error
    jmp .Lvc_op_next

.Lvc_chk_jmp:
    movl IR_DST(%rcx), %edi
    movl IR_LINE(%rcx), %esi
    call vc_check_label
    jmp .Lvc_op_next

.Lvc_chk_jz:
    cmpl $TYPE_BOOL, IR_TYPE(%rcx)
    je .Lvc_jz_lbl
    call vc_err_type
.Lvc_jz_lbl:
    movq 16(%rsp), %rcx
    movl IR_DST(%rcx), %edi
    movl IR_LINE(%rcx), %esi
    call vc_check_label
    movq 16(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi
    movl %ebp, %esi
    movl IR_LINE(%rcx), %edx
    call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_dst:
    movl IR_DST(%rcx), %edi
    movl %ebp, %esi
    movl IR_LINE(%rcx), %edx
    call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_un:
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    movq 16(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_num_un:
    movl IR_TYPE(%rcx), %eax
    cmpl $TYPE_I64, %eax; je .Lvc_chk_un
    cmpl $TYPE_U8,  %eax; je .Lvc_chk_un
    call vc_err_type
    movq 16(%rsp), %rcx
    jmp .Lvc_chk_un

.Lvc_chk_bool_un:
    cmpl $TYPE_BOOL, IR_TYPE(%rcx); je .Lvc_chk_un
    call vc_err_type
    movq 16(%rsp), %rcx
    jmp .Lvc_chk_un

.Lvc_chk_num_bin:
    movl IR_TYPE(%rcx), %eax
    cmpl $TYPE_I64, %eax; je .Lvc_chk_bin_slots
    cmpl $TYPE_U8,  %eax; je .Lvc_chk_bin_slots
    call vc_err_type
    jmp .Lvc_chk_bin_slots

.Lvc_chk_cmp_bin:
    cmpl $TYPE_BOOL, IR_TYPE(%rcx); je .Lvc_chk_bin_slots
    call vc_err_type

.Lvc_chk_bin_slots:
    movq 16(%rsp), %rcx
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    movq 16(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    movq 16(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_arg:
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_call:
    cmpl $0, IR_DST(%rcx)
    jl .Lvc_call_tgt
    movl IR_DST(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
.Lvc_call_tgt:
    movq 16(%rsp), %rcx
    movl IR_SRC1(%rcx), %eax
    cmpl func_count(%rip), %eax
    jb .Lvc_op_next
    movl $406, %edi
    movl $DIAG_VERDICT, %esi
    movl IR_LINE(%rcx), %edx
    movl $1, %ecx
    movl $1, %r8d
    leaq det_bad_call(%rip), %r9
    call diag_add_error
    jmp .Lvc_op_next

.Lvc_chk_ret_op:
    movl $1, 8(%rsp)             # has_ret = 1
    cmpl $0, IR_SRC1(%rcx)
    jl .Lvc_op_next
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_write:
    cmpl $TYPE_I64, IR_TYPE(%rcx); je .Lvc_wr_slot
    call vc_err_type
.Lvc_chk_wbyte:
    cmpl $TYPE_U8, IR_TYPE(%rcx); je .Lvc_wr_slot
    call vc_err_type
.Lvc_wr_slot:
    movq 16(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_arr3:
    call vc_check_elem_type
    movq 16(%rsp), %rcx
    cmpq $1, IR_IMM(%rcx)
    jge .Lvc_arr3_slots
    call vc_err_bad_arr
.Lvc_arr3_slots:
    movq 16(%rsp), %rcx
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    movq 16(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    movq 16(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_sarr_ld:
    call vc_check_elem_type
    movq 16(%rsp), %rcx
    cmpq $1, IR_IMM(%rcx)
    jl .Lvc_sarr_ld_bad
    cmpl $0, IR_SRC2(%rcx)
    jge .Lvc_sarr_ld_slots
.Lvc_sarr_ld_bad:
    call vc_err_bad_arr
.Lvc_sarr_ld_slots:
    movq 16(%rsp), %rcx
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    movq 16(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_sarr_st:
    call vc_check_elem_type
    movq 16(%rsp), %rcx
    cmpq $1, IR_IMM(%rcx)
    jl .Lvc_sarr_st_bad
    cmpl $0, IR_DST(%rcx)
    jge .Lvc_sarr_st_slots
.Lvc_sarr_st_bad:
    call vc_err_bad_arr
.Lvc_sarr_st_slots:
    movq 16(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    movq 16(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_arg0:
    cmpl $TYPE_I64, IR_TYPE(%rcx); je .Lvc_a0_s
    call vc_err_type
.Lvc_a0_s:
    movq 16(%rsp), %rcx
    movl IR_DST(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_arg1:
    cmpl $TYPE_I64, IR_TYPE(%rcx); je .Lvc_a1_s
    call vc_err_type
.Lvc_a1_s:
    movq 16(%rsp), %rcx
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    movq 16(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    jmp .Lvc_op_next

.Lvc_chk_arg2:
    cmpl $TYPE_I64, IR_TYPE(%rcx); je .Lvc_a2_s
    call vc_err_type
.Lvc_a2_s:
    movq 16(%rsp), %rcx
    movl IR_DST(%rcx), %edi;  movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    movq 16(%rsp), %rcx
    movl IR_SRC1(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot
    movq 16(%rsp), %rcx
    movl IR_SRC2(%rcx), %edi; movl %ebp, %esi; movl IR_LINE(%rcx), %edx; call vc_check_slot

.Lvc_op_next:
    incl %r15d
    jmp .Lvc_op_loop

.Lvc_check_ret:
    # Non-void function must have at least one OP_RET (E405)
    cmpl $TYPE_VOID, FN_RET(%r14)
    je .Lvc_fn_next
    cmpl $0, 8(%rsp)
    jne .Lvc_fn_next
    movl $405, %edi
    movl $DIAG_VERDICT, %esi
    movl $1, %edx
    movl $1, %ecx
    movl $1, %r8d
    xorq %r9, %r9
    call diag_add_error

.Lvc_fn_next:
    incl %r12d
    jmp .Lvc_fn_loop

.Lvc_finish:
    cmpl %ebx, err_count(%rip)
    jne .Lvc_reject
    movl $STAGE_PASS, stage5_status(%rip)
    movl $1, verdict_ok(%rip)
    xorl %eax, %eax
    jmp .Lvc_ret

.Lvc_reject:
    movl $STAGE_FAIL, stage5_status(%rip)
    movl $0, verdict_ok(%rip)
    movl $5, %eax

.Lvc_ret:
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Audit helpers
# ---------------------------------------------------------------------------

vc_check_label:
    cmpl $0, %edi
    jl .Lvcl_bad
    cmpl $MAX_VC_LABELS, %edi
    jae .Lvcl_bad
    leaq vc_labels(%rip), %rax
    cmpb $0, (%rax, %rdi, 1)
    jne .Lvcl_ok
.Lvcl_bad:
    movl $402, %edi
    movl %esi, %edx
    movl $DIAG_VERDICT, %esi
    movl $1, %ecx
    movl $1, %r8d
    xorq %r9, %r9
    jmp diag_add_error
.Lvcl_ok:
    ret

vc_check_slot:
    cmpl $0, %edi
    jl .Lvcs_bad
    cmpl %esi, %edi
    jb .Lvcs_ok
.Lvcs_bad:
    movl $403, %edi
    movl $DIAG_VERDICT, %esi
    movl $1, %ecx
    movl $1, %r8d
    xorq %r9, %r9
    jmp diag_add_error
.Lvcs_ok:
    ret

vc_err_type:
    movl $404, %edi
    movl $DIAG_VERDICT, %esi
    movl IR_LINE(%rcx), %edx
    movl $1, %ecx
    movl $1, %r8d
    xorq %r9, %r9
    jmp diag_add_error

# vc_check_elem_type(rcx = IROp*) -> emits E404 if element type not in {i64, u8, bool}
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
vc_check_elem_type:
    movl IR_TYPE(%rcx), %eax
    cmpl $TYPE_I64,  %eax; je .Lvcet_ok
    cmpl $TYPE_U8,   %eax; je .Lvcet_ok
    cmpl $TYPE_BOOL, %eax; je .Lvcet_ok
    jmp vc_err_type
.Lvcet_ok:
    ret

# vc_err_bad_arr(rcx = IROp*) -> emits E406 for invalid array length or static array id
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
vc_err_bad_arr:
    movl $406, %edi
    movl $DIAG_VERDICT, %esi
    movl IR_LINE(%rcx), %edx
    movl $1, %ecx
    movl $1, %r8d
    leaq det_bad_arr(%rip), %r9
    jmp diag_add_error

# ---------------------------------------------------------------------------
# Internal state & strings
# ---------------------------------------------------------------------------
.section .bss
.align 8
vc_labels: .space MAX_VC_LABELS

.section .rodata
tag_code_v1:  .asciz "CODE_v1"
tag_type_v1:  .asciz "TYPE_v1"
tag_mem_v1:   .asciz "MEM_v1"
det_bad_op:   .asciz "unknown or disallowed IR opcode"
det_bad_call: .asciz "call target func_id out of bounds"
det_bad_arr:  .asciz "invalid array length or static array id"

.section .note.GNU-stack,"",@progbits
