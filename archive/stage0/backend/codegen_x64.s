# Assay Stage-0: Stage 6 — Linux x86_64 AT&T Assembly Code Generator
# Matches docs/STAGE0.md §8.
# Hard gate: refuses to emit unless verdict_ok == 1.
# Emits readable standalone .s with _start, rt_write_i64, and direct syscalls (zero libc).

.section .text

.globl codegen_x64_run

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
.equ DIAG_SYS,        0
.equ TYPE_I64,        1
.equ TYPE_U8,         2
.equ TYPE_BOOL,       3
.equ FUNC_SIZE,       64
.equ IR_SIZE,         32
.equ SYM_SIZE,        64
.equ SY_KIND,         0
.equ SY_SLOT,         16
.equ SY_ARRLEN,       48
.equ SYM_STATIC_ARRAY,6

.equ FN_PARAM_CNT,    8
.equ FN_FRAME_BYTES,  16
.equ FN_IR_START,     20
.equ FN_IR_COUNT,     24
.equ FN_NOFF,         32
.equ FN_NLEN,         36

.equ IR_OP,           0
.equ IR_TYPE,         4
.equ IR_DST,          8
.equ IR_SRC1,         12
.equ IR_SRC2,         16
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

# codegen_x64_run() -> eax = 0 (ok), 1 (refused or out_asm_buf overflow)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
codegen_x64_run:
    cmpl $1, verdict_ok(%rip)
    jne .Lcg_refuse

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp

    movq $0, out_asm_len(%rip)

    # Emit header + _start calling main
    leaq cg_hdr(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcg_ovf

    movl main_func_id(%rip), %edi
    movslq %edi, %rdi
    call asm_emit_i64
    testl %eax, %eax; jnz .Lcg_ovf

    leaq cg_start_tail(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcg_ovf

    # Emit each function
    xorl %r12d, %r12d            # func_id
    movl func_count(%rip), %r13d
.Lcg_fn_loop:
    cmpl %r13d, %r12d
    jae .Lcg_runtime

    movl %r12d, cg_cur_func(%rip)
    imull $FUNC_SIZE, %r12d, %eax
    leaq func_buf(%rip), %r14
    addq %rax, %r14              # FuncEntry*

    # Readable comment: "\n# function <name>\n"
    leaq cg_fn_cmt(%rip), %rdi
    call asm_emit_cstr
    movl FN_NOFF(%r14), %eax
    leaq source_buf(%rip), %rdi
    addq %rax, %rdi
    movl FN_NLEN(%r14), %esi
    call asm_emit_bytes
    leaq cg_nl(%rip), %rdi
    call asm_emit_cstr

    # Label: "asy_fn_<id>:\n"
    leaq cg_fn_lbl(%rip), %rdi
    call asm_emit_cstr
    movl %r12d, %edi
    call asm_emit_i64
    leaq cg_colon_nl(%rip), %rdi
    call asm_emit_cstr

    # Prologue
    leaq cg_prologue(%rip), %rdi
    call asm_emit_cstr
    movl FN_FRAME_BYTES(%r14), %eax
    testl %eax, %eax
    jz .Lcg_spill_params
    leaq cg_sub_rsp(%rip), %rdi
    call asm_emit_cstr
    movl FN_FRAME_BYTES(%r14), %edi
    call asm_emit_i64
    leaq cg_rsp_nl(%rip), %rdi
    call asm_emit_cstr

.Lcg_spill_params:
    xorl %ebx, %ebx
    movl FN_PARAM_CNT(%r14), %ebp
.Lcg_sp_loop:
    cmpl %ebp, %ebx
    jae .Lcg_ir_start
    leaq cg_mov(%rip), %rdi
    call asm_emit_cstr
    movl %ebx, %edi
    call cg_arg_reg
    movq %rax, %rdi
    call asm_emit_cstr
    leaq cg_comma_sp(%rip), %rdi
    call asm_emit_cstr
    movl %ebx, %edi
    call cg_emit_slot
    leaq cg_nl(%rip), %rdi
    call asm_emit_cstr
    incl %ebx
    jmp .Lcg_sp_loop

.Lcg_ir_start:
    movl FN_IR_START(%r14), %ebx
    movl %ebx, %ebp
    addl FN_IR_COUNT(%r14), %ebp
.Lcg_ir_loop:
    cmpl %ebp, %ebx
    jae .Lcg_fn_next
    imull $IR_SIZE, %ebx, %eax
    leaq ir_buf(%rip), %r15
    addq %rax, %r15              # IROp*
    movq %r15, %rdi
    call cg_emit_op
    testl %eax, %eax
    jnz .Lcg_ovf
    incl %ebx
    jmp .Lcg_ir_loop

.Lcg_fn_next:
    incl %r12d
    jmp .Lcg_fn_loop

.Lcg_runtime:
    leaq cg_rt_write(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcg_ovf
    leaq cg_rt_oob(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcg_ovf
    leaq cg_rt_argv(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcg_ovf
    leaq cg_rt_file(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcg_ovf
    call cg_emit_static_arrays
    testl %eax, %eax; jnz .Lcg_ovf
    leaq cg_gnu_stack(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcg_ovf
    xorl %eax, %eax
    jmp .Lcg_ret

.Lcg_ovf:
    movl $3, %edi                # E003: out_asm_buf overflow
    movl $DIAG_SYS, %esi
    xorl %edx, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    xorq %r9, %r9
    call diag_add_error
    movl $1, %eax

.Lcg_ret:
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.Lcg_refuse:
    movl $1, %eax
    ret

# ---------------------------------------------------------------------------
# Per-instruction emitter
# ---------------------------------------------------------------------------

cg_emit_op:
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    movq %rdi, %rbx              # IROp*
    movl IR_OP(%rbx), %eax

    cmpl $OP_FUNC_BEGIN, %eax; je .Lco_ok
    cmpl $OP_FUNC_END,   %eax; je .Lco_ok
    cmpl $OP_LABEL,      %eax; je .Lco_label
    cmpl $OP_CONST,      %eax; je .Lco_const
    cmpl $OP_COPY,       %eax; je .Lco_copy
    cmpl $OP_ADD,        %eax; je .Lco_add
    cmpl $OP_SUB,        %eax; je .Lco_sub
    cmpl $OP_MUL,        %eax; je .Lco_mul
    cmpl $OP_DIV,        %eax; je .Lco_div
    cmpl $OP_MOD,        %eax; je .Lco_mod
    cmpl $OP_NEG,        %eax; je .Lco_neg
    cmpl $OP_NOT,        %eax; je .Lco_not
    cmpl $OP_BAND,       %eax; je .Lco_band
    cmpl $OP_BOR,        %eax; je .Lco_bor
    cmpl $OP_BXOR,       %eax; je .Lco_bxor
    cmpl $OP_BNOT,       %eax; je .Lco_bnot
    cmpl $OP_SHL,        %eax; je .Lco_shl
    cmpl $OP_SHR,        %eax; je .Lco_shr
    cmpl $OP_JMP,        %eax; je .Lco_jmp
    cmpl $OP_JZ,         %eax; je .Lco_jz
    cmpl $OP_ARG,        %eax; je .Lco_arg
    cmpl $OP_CALL,       %eax; je .Lco_call
    cmpl $OP_RET,        %eax; je .Lco_ret
    cmpl $OP_WRITE,      %eax; je .Lco_write
    cmpl $OP_ARR_INIT,   %eax; je .Lco_arr_st
    cmpl $OP_ARR_STORE,  %eax; je .Lco_arr_st
    cmpl $OP_ARR_LOAD,   %eax; je .Lco_arr_ld
    cmpl $OP_SARR_STORE, %eax; je .Lco_sarr_st
    cmpl $OP_SARR_LOAD,  %eax; je .Lco_sarr_ld
    cmpl $OP_ARG_COUNT,  %eax; je .Lco_arg_cnt
    cmpl $OP_ARG_LEN,    %eax; je .Lco_arg_len
    cmpl $OP_ARG_BYTE,   %eax; je .Lco_arg_byte
    cmpl $OP_FILE_OPEN_R,%eax; je .Lco_file_or
    cmpl $OP_FILE_OPEN_W,%eax; je .Lco_file_ow
    cmpl $OP_FILE_READ,  %eax; je .Lco_file_rd
    cmpl $OP_FILE_WRITE, %eax; je .Lco_file_wr
    cmpl $OP_FILE_CLOSE, %eax; je .Lco_file_cl
    cmpl $OP_WRITE_BYTE, %eax; je .Lco_wbyte
    cmpl $OP_EQ, %eax
    jb .Lco_ok
    cmpl $OP_GE, %eax
    jbe .Lco_cmp
    jmp .Lco_ok

.Lco_label:
    call cg_emit_lbl_name
    leaq cg_colon_nl(%rip), %rdi
    call asm_emit_cstr
    jmp .Lco_ok

.Lco_const:
    # movabsq $imm, %rax ; movq %rax, dst(%rbp)
    leaq cg_movabs(%rip), %rdi
    call asm_emit_cstr
    movq IR_IMM(%rbx), %rdi
    call asm_emit_i64
    leaq cg_to_rax(%rip), %rdi
    call asm_emit_cstr
    movl IR_DST(%rbx), %edi
    call cg_emit_store_rax
    jmp .Lco_ok

.Lco_copy:
    movl IR_SRC1(%rbx), %edi
    call cg_emit_load_rax
    movl IR_DST(%rbx), %edi
    call cg_emit_store_rax
    jmp .Lco_ok

.Lco_add:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_add_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_sub:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_sub_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_mul:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_mul_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_div:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_div_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_mod:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_mod_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_neg:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    leaq cg_neg_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_not:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    leaq cg_not_inst(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_band:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_band_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_bor:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_bor_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_bxor:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_bxor_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_bnot:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    leaq cg_bnot_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_shl:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_shl_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_shr:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_shr_inst(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_cmp:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_cmp_pre(%rip), %rdi; call asm_emit_cstr
    movl IR_OP(%rbx), %eax
    leaq cg_sete(%rip), %rdi
    cmpl $OP_EQ, %eax; je .Lco_setcc
    leaq cg_setne(%rip), %rdi
    cmpl $OP_NE, %eax; je .Lco_setcc
    leaq cg_setl(%rip), %rdi
    cmpl $OP_LT, %eax; je .Lco_setcc
    leaq cg_setle(%rip), %rdi
    cmpl $OP_LE, %eax; je .Lco_setcc
    leaq cg_setg(%rip), %rdi
    cmpl $OP_GT, %eax; je .Lco_setcc
    leaq cg_setge(%rip), %rdi
.Lco_setcc:
    call asm_emit_cstr
    leaq cg_movzbq(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_jmp:
    leaq cg_jmp(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_lbl_ref
    leaq cg_nl(%rip), %rdi; call asm_emit_cstr
    jmp .Lco_ok

.Lco_jz:
    leaq cg_cmp0(%rip), %rdi; call asm_emit_cstr
    movl IR_SRC1(%rbx), %edi; call cg_emit_slot
    leaq cg_je(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_lbl_ref
    leaq cg_nl(%rip), %rdi; call asm_emit_cstr
    jmp .Lco_ok

.Lco_arg:
    leaq cg_mov(%rip), %rdi; call asm_emit_cstr
    movl IR_SRC1(%rbx), %edi; call cg_emit_slot
    leaq cg_comma_sp(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_arg_reg
    movq %rax, %rdi; call asm_emit_cstr
    leaq cg_nl(%rip), %rdi; call asm_emit_cstr
    jmp .Lco_ok

.Lco_call:
    leaq cg_call_fn(%rip), %rdi; call asm_emit_cstr
    movl IR_SRC1(%rbx), %edi; call asm_emit_i64
    leaq cg_nl(%rip), %rdi; call asm_emit_cstr
    cmpl $0, IR_DST(%rbx)
    jl .Lco_ok
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_ret:
    cmpl $0, IR_SRC1(%rbx)
    jl .Lco_epilogue
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
.Lco_epilogue:
    leaq cg_epilogue(%rip), %rdi; call asm_emit_cstr
    jmp .Lco_ok

.Lco_write:
    leaq cg_mov(%rip), %rdi; call asm_emit_cstr
    movl IR_SRC1(%rbx), %edi; call cg_emit_slot
    leaq cg_to_rdi_call(%rip), %rdi; call asm_emit_cstr
    jmp .Lco_ok

.Lco_arr_st:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rcx
    movq IR_IMM(%rbx), %rdi;  call cg_emit_bounds_check
    leaq cg_lea_rbp(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi;  call cg_emit_slot
    leaq cg_to_rsi(%rip), %rdi; call asm_emit_cstr
    leaq cg_neg_rcx(%rip), %rdi; call asm_emit_cstr
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rax
    call cg_maybe_mask_u8
    leaq cg_st_idx(%rip), %rdi; call asm_emit_cstr
    jmp .Lco_ok

.Lco_arr_ld:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rcx
    movq IR_IMM(%rbx), %rdi;  call cg_emit_bounds_check
    leaq cg_lea_rbp(%rip), %rdi; call asm_emit_cstr
    movl IR_SRC2(%rbx), %edi; call cg_emit_slot
    leaq cg_to_rsi(%rip), %rdi; call asm_emit_cstr
    leaq cg_neg_rcx(%rip), %rdi; call asm_emit_cstr
    leaq cg_ld_idx(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi;  call cg_emit_store_rax
    jmp .Lco_ok

.Lco_sarr_st:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rcx
    movq IR_IMM(%rbx), %rdi;  call cg_emit_bounds_check
    leaq cg_lea_sarr(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi;  call asm_emit_i64
    leaq cg_rip_rsi(%rip), %rdi; call asm_emit_cstr
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rax
    call cg_maybe_mask_u8
    leaq cg_st_idx(%rip), %rdi; call asm_emit_cstr
    jmp .Lco_ok

.Lco_sarr_ld:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rcx
    movq IR_IMM(%rbx), %rdi;  call cg_emit_bounds_check
    leaq cg_lea_sarr(%rip), %rdi; call asm_emit_cstr
    movl IR_SRC2(%rbx), %edi; call asm_emit_i64
    leaq cg_rip_rsi(%rip), %rdi; call asm_emit_cstr
    leaq cg_ld_idx(%rip), %rdi; call asm_emit_cstr
    call cg_maybe_mask_u8
    movl IR_DST(%rbx), %edi;  call cg_emit_store_rax
    jmp .Lco_ok

.Lco_arg_cnt:
    leaq cg_ld_argc(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_arg_len:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    leaq cg_call_arglen(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_arg_byte:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_call_argbyte(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_file_or:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    leaq cg_call_for(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_file_ow:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    leaq cg_call_fow(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_file_rd:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    leaq cg_call_frd(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_file_wr:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    movl IR_SRC2(%rbx), %edi; call cg_emit_load_rcx
    leaq cg_call_fwr(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_file_cl:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    leaq cg_call_fcl(%rip), %rdi; call asm_emit_cstr
    movl IR_DST(%rbx), %edi; call cg_emit_store_rax
    jmp .Lco_ok

.Lco_wbyte:
    movl IR_SRC1(%rbx), %edi; call cg_emit_load_rax
    leaq cg_call_wbyte(%rip), %rdi; call asm_emit_cstr

.Lco_ok:
    # Return last asm_emit overflow flag? Simple check against OUT_ASM_CAP:
    xorl %eax, %eax
    cmpq $4194304, out_asm_len(%rip)
    jb .Lco_done
    movl $1, %eax
.Lco_done:
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Tiny emitter helpers
# ---------------------------------------------------------------------------

cg_maybe_mask_u8:
    cmpl $TYPE_U8, IR_TYPE(%rbx)
    jne .Lmu8_done
    leaq cg_mask_u8(%rip), %rdi
    jmp asm_emit_cstr
.Lmu8_done:
    ret

# cg_emit_slot(edi = slot_id) -> writes "-((slot+1)*8)(%rbp)"
cg_emit_slot:
    incl %edi
    imull $8, %edi, %edi
    negl %edi
    movslq %edi, %rdi
    call asm_emit_i64
    leaq cg_rbp_sfx(%rip), %rdi
    jmp asm_emit_cstr

cg_emit_load_rax:
    pushq %rdi
    leaq cg_mov(%rip), %rdi
    call asm_emit_cstr
    popq %rdi
    call cg_emit_slot
    leaq cg_to_rax(%rip), %rdi
    jmp asm_emit_cstr

cg_emit_load_rcx:
    pushq %rdi
    leaq cg_mov(%rip), %rdi
    call asm_emit_cstr
    popq %rdi
    call cg_emit_slot
    leaq cg_to_rcx(%rip), %rdi
    jmp asm_emit_cstr

cg_emit_store_rax:
    pushq %rdi
    leaq cg_mov_rax_to(%rip), %rdi
    call asm_emit_cstr
    popq %rdi
    call cg_emit_slot
    leaq cg_nl(%rip), %rdi
    jmp asm_emit_cstr

cg_emit_lbl_name:
    leaq cg_lbl_pre(%rip), %rdi
    call asm_emit_cstr
    movl cg_cur_func(%rip), %edi
    call asm_emit_i64
    leaq cg_underscore(%rip), %rdi
    call asm_emit_cstr
    movl IR_DST(%rbx), %edi
    jmp asm_emit_i64

cg_emit_lbl_ref:
    pushq %rdi
    leaq cg_lbl_pre(%rip), %rdi
    call asm_emit_cstr
    movl cg_cur_func(%rip), %edi
    call asm_emit_i64
    leaq cg_underscore(%rip), %rdi
    call asm_emit_cstr
    popq %rdi
    jmp asm_emit_i64

cg_arg_reg:
    cmpl $0, %edi; je .Lar_0
    cmpl $1, %edi; je .Lar_1
    cmpl $2, %edi; je .Lar_2
    cmpl $3, %edi; je .Lar_3
    cmpl $4, %edi; je .Lar_4
    leaq reg_r9(%rip), %rax; ret
.Lar_0: leaq reg_rdi(%rip), %rax; ret
.Lar_1: leaq reg_rsi(%rip), %rax; ret
.Lar_2: leaq reg_rdx(%rip), %rax; ret
.Lar_3: leaq reg_rcx(%rip), %rax; ret
.Lar_4: leaq reg_r8(%rip),  %rax; ret

# cg_emit_bounds_check(rdi = arrlen) -> emits unsigned bounds check against %rcx
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
cg_emit_bounds_check:
    pushq %rdi
    leaq cg_movabs(%rip), %rdi
    call asm_emit_cstr
    popq %rdi
    call asm_emit_i64
    leaq cg_to_rax(%rip), %rdi
    call asm_emit_cstr
    leaq cg_oob_cmp(%rip), %rdi
    jmp asm_emit_cstr

# cg_emit_static_arrays() -> eax = 0 (ok), 1 (overflow); emits .bss static array symbols
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
cg_emit_static_arrays:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp

    xorl %ebx, %ebx
    movl sym_count(%rip), %r12d
    xorl %r14d, %r14d            # emitted .section .bss header?
.Lcsa_loop:
    cmpl %r12d, %ebx
    jae .Lcsa_ok
    imull $SYM_SIZE, %ebx, %eax
    leaq sym_buf(%rip), %r13
    addq %rax, %r13
    cmpl $SYM_STATIC_ARRAY, SY_KIND(%r13)
    jne .Lcsa_next
    testl %r14d, %r14d
    jnz .Lcsa_emit
    leaq cg_bss_hdr(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcsa_ovf
    movl $1, %r14d
.Lcsa_emit:
    leaq cg_align8(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcsa_ovf
    leaq cg_sarr_lbl(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcsa_ovf
    movl SY_SLOT(%r13), %edi
    call asm_emit_i64
    testl %eax, %eax; jnz .Lcsa_ovf
    leaq cg_space_sfx(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcsa_ovf
    movl SY_ARRLEN(%r13), %edi
    imull $8, %edi, %edi
    call asm_emit_i64
    testl %eax, %eax; jnz .Lcsa_ovf
    leaq cg_nl(%rip), %rdi
    call asm_emit_cstr
    testl %eax, %eax; jnz .Lcsa_ovf
.Lcsa_next:
    incl %ebx
    jmp .Lcsa_loop
.Lcsa_ok:
    xorl %eax, %eax
    jmp .Lcsa_ret
.Lcsa_ovf:
    movl $1, %eax
.Lcsa_ret:
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# State & emitted assembly fragments
# ---------------------------------------------------------------------------
.section .bss
.align 4
cg_cur_func: .space 4

.section .rodata
cg_hdr:
    .ascii "# Generated by Assay Stage-0 (assay0) — Linux x86_64, zero libc\n"
    .ascii ".section .text\n"
    .ascii ".globl _start\n\n"
    .ascii "_start:\n"
    .ascii "    movq 0(%rsp), %rax\n"
    .ascii "    movq %rax, rt_argc(%rip)\n"
    .ascii "    leaq 8(%rsp), %rax\n"
    .ascii "    movq %rax, rt_argv(%rip)\n"
    .ascii "    movq $-1, rt_wfd(%rip)\n"
    .asciz "    call asy_fn_"
cg_start_tail:
    .ascii "\n    pushq %rax\n"
    .ascii "    subq $8, %rsp\n"
    .ascii "    call rt_wflush\n"
    .ascii "    addq $8, %rsp\n"
    .ascii "    popq %rdi\n"
    .ascii "    movl $60, %eax\n"
    .ascii "    syscall\n"
    .asciz "    hlt\n"

cg_fn_cmt:    .asciz "\n# function "
cg_fn_lbl:    .asciz "asy_fn_"
cg_colon_nl:  .asciz ":\n"
cg_nl:        .asciz "\n"
cg_prologue:  .asciz "    pushq %rbp\n    movq %rsp, %rbp\n"
cg_sub_rsp:   .asciz "    subq $"
cg_rsp_nl:    .asciz ", %rsp\n"
cg_epilogue:  .asciz "    movq %rbp, %rsp\n    popq %rbp\n    ret\n"
cg_mov:       .asciz "    movq "
cg_movabs:    .asciz "    movabsq $"
cg_mov_rax_to:.asciz "    movq %rax, "
cg_to_rax:    .asciz ", %rax\n"
cg_to_rcx:    .asciz ", %rcx\n"
cg_comma_sp:  .asciz ", "
cg_rbp_sfx:   .asciz "(%rbp)"
cg_add_inst:  .asciz "    addq %rcx, %rax\n"
cg_sub_inst:  .asciz "    subq %rcx, %rax\n"
cg_mul_inst:  .asciz "    imulq %rcx, %rax\n"
cg_div_inst:  .asciz "    cqto\n    idivq %rcx\n"
cg_mod_inst:  .asciz "    cqto\n    idivq %rcx\n    movq %rdx, %rax\n"
cg_neg_inst:  .asciz "    negq %rax\n"
cg_not_inst:  .asciz "    xorq $1, %rax\n"
cg_band_inst: .asciz "    andq %rcx, %rax\n"
cg_bor_inst:  .asciz "    orq %rcx, %rax\n"
cg_bxor_inst: .asciz "    xorq %rcx, %rax\n"
cg_bnot_inst: .asciz "    notq %rax\n"
cg_shl_inst:  .asciz "    shlq %cl, %rax\n"
cg_shr_inst:  .asciz "    shrq %cl, %rax\n"
cg_mask_u8:   .asciz "    andq $0xff, %rax\n"
cg_cmp_pre:   .asciz "    cmpq %rcx, %rax\n"
cg_sete:      .asciz "    sete %al\n"
cg_setne:     .asciz "    setne %al\n"
cg_setl:      .asciz "    setl %al\n"
cg_setle:     .asciz "    setle %al\n"
cg_setg:      .asciz "    setg %al\n"
cg_setge:     .asciz "    setge %al\n"
cg_movzbq:    .asciz "    movzbq %al, %rax\n"
cg_jmp:       .asciz "    jmp "
cg_cmp0:      .asciz "    cmpq $0, "
cg_je:        .asciz "\n    je "
cg_call_fn:   .asciz "    call asy_fn_"
cg_to_rdi_call:.asciz ", %rdi\n    call rt_write_i64\n"
cg_lbl_pre:   .asciz ".L_f"
cg_underscore:.asciz "_"

reg_rdi: .asciz "%rdi"
reg_rsi: .asciz "%rsi"
reg_rdx: .asciz "%rdx"
reg_rcx: .asciz "%rcx"
reg_r8:  .asciz "%r8"
reg_r9:  .asciz "%r9"

# Tiny standalone rt_write_i64 helper emitted at end of every Assay binary
cg_rt_write:
    .ascii "\n# Built-in runtime: write(i64) with trailing newline via Linux sys_write\n"
    .ascii "rt_write_i64:\n"
    .ascii "    subq $40, %rsp\n"
    .ascii "    movq %rdi, %rax\n"
    .ascii "    xorl %r8d, %r8d\n"
    .ascii "    testq %rax, %rax\n"
    .ascii "    jns .Lrt_pos\n"
    .ascii "    movl $1, %r8d\n"
    .ascii "    negq %rax\n"
    .ascii ".Lrt_pos:\n"
    .ascii "    leaq 32(%rsp), %r9\n"
    .ascii "    movq %r9, %rcx\n"
    .ascii "    decq %rcx\n"
    .ascii "    movb $10, (%rcx)\n"
    .ascii "    movl $10, %esi\n"
    .ascii "    testq %rax, %rax\n"
    .ascii "    jnz .Lrt_loop\n"
    .ascii "    decq %rcx\n"
    .ascii "    movb $48, (%rcx)\n"
    .ascii "    jmp .Lrt_sign\n"
    .ascii ".Lrt_loop:\n"
    .ascii "    testq %rax, %rax\n"
    .ascii "    jz .Lrt_sign\n"
    .ascii "    xorl %edx, %edx\n"
    .ascii "    divq %rsi\n"
    .ascii "    addb $48, %dl\n"
    .ascii "    decq %rcx\n"
    .ascii "    movb %dl, (%rcx)\n"
    .ascii "    jmp .Lrt_loop\n"
    .ascii ".Lrt_sign:\n"
    .ascii "    testl %r8d, %r8d\n"
    .ascii "    jz .Lrt_sys\n"
    .ascii "    decq %rcx\n"
    .ascii "    movb $45, (%rcx)\n"
    .ascii ".Lrt_sys:\n"
    .ascii "    movq %rcx, %rsi\n"
    .ascii "    movq %r9, %rdx\n"
    .ascii "    subq %rcx, %rdx\n"
    .ascii "    movl $1, %edi\n"
    .ascii "    movl $1, %eax\n"
    .ascii "    syscall\n"
    .ascii "    addq $40, %rsp\n"
    .asciz "    ret\n\n"

# Runtime bounds-check abort helper (writes message to stderr and exits 134)
cg_rt_oob:
    .ascii "rt_oob_abort:\n"
    .ascii "    movl $2, %edi\n"
    .ascii "    leaq rt_oob_msg(%rip), %rsi\n"
    .ascii "    movl $33, %edx\n"
    .ascii "    movl $1, %eax\n"
    .ascii "    syscall\n"
    .ascii "    movl $134, %edi\n"
    .ascii "    movl $60, %eax\n"
    .ascii "    syscall\n"
    .ascii "    hlt\n\n"
    .ascii ".section .rodata\n"
    .asciz "rt_oob_msg: .ascii \"assay: array index out of bounds\\n\"\n\n"

cg_rt_argv:
    .ascii ".section .text\n"
    .ascii "rt_arg_len:\n"
    .ascii "    testq %rdi, %rdi\n"
    .ascii "    js .Lrt_al_neg\n"
    .ascii "    cmpq rt_argc(%rip), %rdi\n"
    .ascii "    jge .Lrt_al_neg\n"
    .ascii "    movq rt_argv(%rip), %rax\n"
    .ascii "    movq (%rax, %rdi, 8), %rsi\n"
    .ascii "    xorq %rax, %rax\n"
    .ascii ".Lrt_al_loop:\n"
    .ascii "    cmpb $0, (%rsi, %rax, 1)\n"
    .ascii "    je .Lrt_al_done\n"
    .ascii "    incq %rax\n"
    .ascii "    jmp .Lrt_al_loop\n"
    .ascii ".Lrt_al_neg:\n"
    .ascii "    movq $-1, %rax\n"
    .ascii ".Lrt_al_done:\n"
    .ascii "    ret\n\n"
    .ascii "rt_arg_byte:\n"
    .ascii "    testq %rdi, %rdi\n"
    .ascii "    js .Lrt_ab_neg\n"
    .ascii "    cmpq rt_argc(%rip), %rdi\n"
    .ascii "    jge .Lrt_ab_neg\n"
    .ascii "    testq %rsi, %rsi\n"
    .ascii "    js .Lrt_ab_neg\n"
    .ascii "    movq rt_argv(%rip), %rax\n"
    .ascii "    movq (%rax, %rdi, 8), %rdx\n"
    .ascii "    xorq %rcx, %rcx\n"
    .ascii ".Lrt_ab_loop:\n"
    .ascii "    cmpb $0, (%rdx, %rcx, 1)\n"
    .ascii "    je .Lrt_ab_neg\n"
    .ascii "    cmpq %rsi, %rcx\n"
    .ascii "    je .Lrt_ab_hit\n"
    .ascii "    incq %rcx\n"
    .ascii "    jmp .Lrt_ab_loop\n"
    .ascii ".Lrt_ab_hit:\n"
    .ascii "    movzbq (%rdx, %rcx, 1), %rax\n"
    .ascii "    ret\n"
    .ascii ".Lrt_ab_neg:\n"
    .ascii "    movq $-1, %rax\n"
    .ascii "    ret\n\n"
    .ascii ".section .bss\n"
    .ascii ".align 8\n"
    .ascii "rt_argc: .space 8\n"
    .asciz "rt_argv: .space 8\n\n"

cg_ld_argc:     .asciz "    movq rt_argc(%rip), %rax\n"
cg_call_arglen: .asciz "    movq %rax, %rdi\n    call rt_arg_len\n"
cg_call_argbyte:.asciz "    movq %rax, %rdi\n    movq %rcx, %rsi\n    call rt_arg_byte\n"

cg_rt_file:
    .ascii ".section .text\n"
    .ascii "rt_file_open_read:\n"
    .ascii "    testq %rdi, %rdi\n"
    .ascii "    js .Lrt_for_err\n"
    .ascii "    cmpq rt_argc(%rip), %rdi\n"
    .ascii "    jge .Lrt_for_err\n"
    .ascii "    movq rt_argv(%rip), %rax\n"
    .ascii "    movq (%rax, %rdi, 8), %rdi\n"
    .ascii "    xorl %esi, %esi\n"
    .ascii "    xorl %edx, %edx\n"
    .ascii "    movl $2, %eax\n"
    .ascii "    syscall\n"
    .ascii "    ret\n"
    .ascii ".Lrt_for_err:\n"
    .ascii "    movq $-1, %rax\n"
    .ascii "    ret\n\n"
    .ascii "rt_file_open_write:\n"
    .ascii "    testq %rdi, %rdi\n"
    .ascii "    js .Lrt_fow_err\n"
    .ascii "    cmpq rt_argc(%rip), %rdi\n"
    .ascii "    jge .Lrt_fow_err\n"
    .ascii "    movq rt_argv(%rip), %rax\n"
    .ascii "    movq (%rax, %rdi, 8), %rdi\n"
    .ascii "    movl $577, %esi\n"
    .ascii "    movl $420, %edx\n"
    .ascii "    movl $2, %eax\n"
    .ascii "    syscall\n"
    .ascii "    ret\n"
    .ascii ".Lrt_fow_err:\n"
    .ascii "    movq $-1, %rax\n"
    .ascii "    ret\n\n"
    .ascii "rt_file_read:\n"
    .ascii "    subq $8, %rsp\n"
    .ascii "    movq %rsp, %rsi\n"
    .ascii "    movl $1, %edx\n"
    .ascii "    xorl %eax, %eax\n"
    .ascii "    syscall\n"
    .ascii "    cmpq $1, %rax\n"
    .ascii "    jne .Lrt_fr_eof\n"
    .ascii "    movzbq (%rsp), %rax\n"
    .ascii "    addq $8, %rsp\n"
    .ascii "    ret\n"
    .ascii ".Lrt_fr_eof:\n"
    .ascii "    movq $-1, %rax\n"
    .ascii "    addq $8, %rsp\n"
    .ascii "    ret\n\n"
    .ascii "rt_wflush:\n"
    .ascii "    movq rt_wlen(%rip), %rdx\n"
    .ascii "    testq %rdx, %rdx\n"
    .ascii "    jz .Lrt_wf_done\n"
    .ascii "    movq rt_wfd(%rip), %rdi\n"
    .ascii "    testq %rdi, %rdi\n"
    .ascii "    js .Lrt_wf_done\n"
    .ascii "    leaq rt_wbuf(%rip), %rsi\n"
    .ascii ".Lrt_wf_loop:\n"
    .ascii "    movl $1, %eax\n"
    .ascii "    syscall\n"
    .ascii "    testq %rax, %rax\n"
    .ascii "    js .Lrt_wf_done\n"
    .ascii "    addq %rax, %rsi\n"
    .ascii "    subq %rax, %rdx\n"
    .ascii "    jnz .Lrt_wf_loop\n"
    .ascii ".Lrt_wf_done:\n"
    .ascii "    movq $0, rt_wlen(%rip)\n"
    .ascii "    ret\n\n"
    .ascii "rt_file_write:\n"
    .ascii "    cmpq rt_wfd(%rip), %rdi\n"
    .ascii "    je .Lrt_fw_same\n"
    .ascii "    pushq %rdi\n"
    .ascii "    pushq %rsi\n"
    .ascii "    subq $8, %rsp\n"
    .ascii "    call rt_wflush\n"
    .ascii "    addq $8, %rsp\n"
    .ascii "    popq %rsi\n"
    .ascii "    popq %rdi\n"
    .ascii "    movq %rdi, rt_wfd(%rip)\n"
    .ascii ".Lrt_fw_same:\n"
    .ascii "    movq rt_wlen(%rip), %rcx\n"
    .ascii "    cmpq $65536, %rcx\n"
    .ascii "    jb .Lrt_fw_store\n"
    .ascii "    pushq %rdi\n"
    .ascii "    pushq %rsi\n"
    .ascii "    subq $8, %rsp\n"
    .ascii "    call rt_wflush\n"
    .ascii "    addq $8, %rsp\n"
    .ascii "    popq %rsi\n"
    .ascii "    popq %rdi\n"
    .ascii "    xorq %rcx, %rcx\n"
    .ascii ".Lrt_fw_store:\n"
    .ascii "    leaq rt_wbuf(%rip), %rax\n"
    .ascii "    movb %sil, (%rax, %rcx, 1)\n"
    .ascii "    incq %rcx\n"
    .ascii "    movq %rcx, rt_wlen(%rip)\n"
    .ascii "    movq $1, %rax\n"
    .ascii "    ret\n\n"
    .ascii "rt_file_close:\n"
    .ascii "    cmpq rt_wfd(%rip), %rdi\n"
    .ascii "    jne .Lrt_fc_sys\n"
    .ascii "    pushq %rdi\n"
    .ascii "    call rt_wflush\n"
    .ascii "    popq %rdi\n"
    .ascii "    movq $-1, rt_wfd(%rip)\n"
    .ascii ".Lrt_fc_sys:\n"
    .ascii "    movl $3, %eax\n"
    .ascii "    syscall\n"
    .ascii "    ret\n\n"
    .ascii ".section .bss\n"
    .ascii ".align 8\n"
    .ascii "rt_wfd: .space 8\n"
    .ascii "rt_wlen: .space 8\n"
    .ascii "rt_wbuf: .space 65536\n"
    .ascii ".section .text\n"
    .ascii "rt_write_byte:\n"
    .ascii "    subq $8, %rsp\n"
    .ascii "    movb %dil, (%rsp)\n"
    .ascii "    movq %rsp, %rsi\n"
    .ascii "    movl $1, %edx\n"
    .ascii "    movl $1, %edi\n"
    .ascii "    movl $1, %eax\n"
    .ascii "    syscall\n"
    .ascii "    addq $8, %rsp\n"
    .ascii "    ret\n\n"

cg_call_for: .asciz "    movq %rax, %rdi\n    call rt_file_open_read\n"
cg_call_fow: .asciz "    movq %rax, %rdi\n    call rt_file_open_write\n"
cg_call_frd: .asciz "    movq %rax, %rdi\n    call rt_file_read\n"
cg_call_fwr: .asciz "    movq %rax, %rdi\n    movq %rcx, %rsi\n    call rt_file_write\n"
cg_call_fcl: .asciz "    movq %rax, %rdi\n    call rt_file_close\n"
cg_call_wbyte:.asciz "    movq %rax, %rdi\n    call rt_write_byte\n"
cg_bss_hdr:   .asciz ".section .bss\n"
cg_align8:    .asciz ".align 8\n"
cg_sarr_lbl:  .asciz "asy_sarr_"
cg_space_sfx: .asciz ": .space "
cg_lea_rbp:   .asciz "    leaq "
cg_to_rsi:    .asciz ", %rsi\n"
cg_lea_sarr:  .asciz "    leaq asy_sarr_"
cg_rip_rsi:   .asciz "(%rip), %rsi\n"
cg_neg_rcx:   .asciz "    negq %rcx\n"
cg_oob_cmp:   .asciz "    cmpq %rax, %rcx\n    jae rt_oob_abort\n"
cg_st_idx:    .asciz "    movq %rax, (%rsi, %rcx, 8)\n"
cg_ld_idx:    .asciz "    movq (%rsi, %rcx, 8), %rax\n"
cg_gnu_stack: .asciz "\n.section .note.GNU-stack,\"\",@progbits\n"

.section .note.GNU-stack,"",@progbits
