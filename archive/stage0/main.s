# Assay Stage-0 Compiler Entry Point (`build/assay0`)
# Usage: assay0 <input.asy> <output.s> [--dump-ir] [--test-tamper-ir]
# Exit codes:
#   0 = APPROVED (output .s emitted)
#   1 = usage / I/O / static buffer overflow
#   2 = rejected by CODE CHECKER
#   3 = rejected by TYPE CHECKER
#   4 = rejected by MEMORY CHECKER
#   5 = rejected by FINAL VERDICT CHECKER

.section .text
.globl _start

.equ DIAG_SYS,   0
.equ SOURCE_CAP, 1048576

_start:
    # Grab argc/argv from Linux initial stack frame
    movq 0(%rsp), %r12           # argc
    leaq 8(%rsp), %r13           # argv[]

    # Align stack for System V calls
    andq $-16, %rsp

    call memory_reset

    # Require at least <input.asy> and <output.s> (argc >= 3)
    cmpq $3, %r12
    jb .Lm_bad_args

    movq 8(%r13), %rax
    movq %rax, in_path_ptr(%rip)
    movq 16(%r13), %rax
    movq %rax, out_path_ptr(%rip)

    # Parse optional flags argv[3..]
    movq $3, %rbx
.Lm_arg_loop:
    cmpq %r12, %rbx
    jae .Lm_read_in
    movq (%r13, %rbx, 8), %r14
    movq %r14, %rdi
    leaq flag_dump_str(%rip), %rsi
    call str_eq
    testl %eax, %eax
    jz .Lm_chk_tamper
    movl $1, flag_dump_ir(%rip)
    jmp .Lm_arg_next
.Lm_chk_tamper:
    movq %r14, %rdi
    leaq flag_tamper_str(%rip), %rsi
    call str_eq
    testl %eax, %eax
    jz .Lm_bad_args
    movl $1, flag_tamper_ir(%rip)
.Lm_arg_next:
    incq %rbx
    jmp .Lm_arg_loop

.Lm_bad_args:
    movl $1, %edi                # E001
    movl $DIAG_SYS, %esi
    xorl %edx, %edx; xorl %ecx, %ecx; xorl %r8d, %r8d; xorq %r9, %r9
    call diag_add_error
    call diag_print_all
    xorl %edi, %edi
    call diag_print_verdict
    movl $1, %edi
    call io_exit

.Lm_read_in:
    # Open input.asy
    movq in_path_ptr(%rip), %rdi
    call io_open_read
    testq %rax, %rax
    js .Lm_io_err
    movq %rax, %r14              # fd

    # Read up to SOURCE_CAP + 1 to detect > 64 KB overflow cleanly
    xorq %r15, %r15              # total read
.Lm_rd_loop:
    movq $SOURCE_CAP, %rdx
    subq %r15, %rdx
    jz .Lm_rd_check_ovf
    movq %r14, %rdi
    leaq source_buf(%rip), %rsi
    addq %r15, %rsi
    call io_read
    testq %rax, %rax
    js .Lm_rd_err
    jz .Lm_rd_done
    addq %rax, %r15
    jmp .Lm_rd_loop

.Lm_rd_check_ovf:
    # Probe 1 extra byte into io_scratch_buf
    movq %r14, %rdi
    leaq io_scratch_buf(%rip), %rsi
    movl $1, %edx
    call io_read
    testq %rax, %rax
    jle .Lm_rd_done
    movq %r14, %rdi
    call io_close
    movl $2, %edi                # E002: > 64 KB
    movl $DIAG_SYS, %esi
    xorl %edx, %edx; xorl %ecx, %ecx; xorl %r8d, %r8d; xorq %r9, %r9
    call diag_add_error
    call diag_print_all
    xorl %edi, %edi
    call diag_print_verdict
    movl $1, %edi
    call io_exit

.Lm_rd_err:
    movq %r14, %rdi
    call io_close
.Lm_io_err:
    movl $1, %edi                # E001
    movl $DIAG_SYS, %esi
    xorl %edx, %edx; xorl %ecx, %ecx; xorl %r8d, %r8d; xorq %r9, %r9
    call diag_add_error
    call diag_print_all
    xorl %edi, %edi
    call diag_print_verdict
    movl $1, %edi
    call io_exit

.Lm_rd_done:
    movq %r14, %rdi
    call io_close
    movq %r15, source_len(%rip)

    # -----------------------------------------------------------------------
    # Fail-closed 6-stage pipeline
    # -----------------------------------------------------------------------

    # Stage 1: CODE CHECKER
    call code_checker_run
    testl %eax, %eax
    jnz .Lm_reject

    # Stage 2: TYPE CHECKER
    call type_checker_run
    testl %eax, %eax
    jnz .Lm_reject

    # Stage 3: IR LOWERING
    call ir_lower_run
    testl %eax, %eax
    jnz .Lm_reject

    cmpl $0, flag_dump_ir(%rip)
    je .Lm_stage4
    call ir_dump

.Lm_stage4:
    # Stage 4: MEMORY CHECKER
    call memory_checker_run
    movl %eax, %ebx
    call diag_print_mem_table
    testl %ebx, %ebx
    jnz .Lm_reject_ebx

    # Stage 5: FINAL VERDICT CHECKER
    call verdict_checker_run
    testl %eax, %eax
    jnz .Lm_reject

    # Stage 6: CODEGEN (only runs if verdict_ok == 1)
    call codegen_x64_run
    testl %eax, %eax
    jnz .Lm_reject

    # Write output .s file
    movq out_path_ptr(%rip), %rdi
    call io_open_write
    testq %rax, %rax
    js .Lm_io_err
    movq %rax, %r14
    movq %r14, %rdi
    leaq out_asm_buf(%rip), %rsi
    movq out_asm_len(%rip), %rdx
    call io_write_bytes
    movq %rax, %rbx
    movq %r14, %rdi
    call io_close
    testq %rbx, %rbx
    jnz .Lm_io_err

    # Print any non-blocking warnings (e.g., W301), then APPROVED Verdict Box
    call diag_print_all
    movl $1, %edi                # emitted_flag = 1
    call diag_print_verdict
    xorl %edi, %edi
    call io_exit

.Lm_reject_ebx:
    movl %ebx, %eax
.Lm_reject:
    movl %eax, %ebx              # exit code (1..5)
    call diag_print_all
    xorl %edi, %edi              # emitted_flag = 0
    call diag_print_verdict
    movl %ebx, %edi
    call io_exit

.section .rodata
flag_dump_str:   .asciz "--dump-ir"
flag_tamper_str: .asciz "--test-tamper-ir"

.section .note.GNU-stack,"",@progbits
