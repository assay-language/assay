# Assay Stage-0: Raw Linux x86_64 Syscalls, Formatting & Buffer Utilities
# Zero libc — talks directly to the kernel via syscall.

.section .text

.globl io_open_read, io_open_write, io_read, io_close, io_exit
.globl io_write_bytes, io_write_str, io_write_char, io_write_repeat
.globl io_write_u64, io_write_i64, io_write_u64_pad, io_write_hex64
.globl str_len, str_eq, mem_eq, mem_copy, mem_zero
.globl asm_emit_bytes, asm_emit_cstr, asm_emit_i64

.equ SYS_READ,    0
.equ SYS_WRITE,   1
.equ SYS_OPEN,    2
.equ SYS_CLOSE,   3
.equ SYS_EXIT,    60

.equ O_RDONLY,    0
.equ O_WRONLY_CT, 0x241          # O_WRONLY | O_CREAT | O_TRUNC
.equ OUT_ASM_CAP, 1048576

# ---------------------------------------------------------------------------
# Linux syscall wrappers
# ---------------------------------------------------------------------------

# io_open_read(rdi = path_cstr) -> rax = fd (or <0 on error)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdx, r11
io_open_read:
    movl $SYS_OPEN, %eax
    xorl %esi, %esi              # O_RDONLY
    xorl %edx, %edx
    syscall
    ret

# io_open_write(rdi = path_cstr) -> rax = fd (or <0 on error)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdx, r11
io_open_write:
    movl $SYS_OPEN, %eax
    movl $O_WRONLY_CT, %esi
    movl $0644, %edx
    syscall
    ret

# io_read(rdi = fd, rsi = buf, rdx = len) -> rax = bytes_read (or <0)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, r11
io_read:
    movl $SYS_READ, %eax
    syscall
    ret

# io_close(rdi = fd) -> rax = 0 (or <0)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, r11
io_close:
    movl $SYS_CLOSE, %eax
    syscall
    ret

# io_exit(rdi = code) -> noreturn
# preserves: none | clobbers: rax, rcx, r11
io_exit:
    movl $SYS_EXIT, %eax
    syscall
    hlt

# ---------------------------------------------------------------------------
# Writing helpers (loop cleanly on partial sys_write)
# ---------------------------------------------------------------------------

# io_write_bytes(rdi = fd, rsi = buf, rdx = len) -> rax = 0 (ok) / <0 (err)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdx, r8, r9, r10, r11
io_write_bytes:
    testq %rdx, %rdx
    jz .Lwb_done
    movq %rdi, %r8               # r8 = fd
    movq %rsi, %r9               # r9 = current ptr
    movq %rdx, %r10              # r10 = remaining
.Lwb_loop:
    movl $SYS_WRITE, %eax
    movq %r8, %rdi
    movq %r9, %rsi
    movq %r10, %rdx
    syscall
    testq %rax, %rax
    js .Lwb_err
    addq %rax, %r9
    subq %rax, %r10
    jnz .Lwb_loop
.Lwb_done:
    xorl %eax, %eax
    ret
.Lwb_err:
    ret

# io_write_str(rdi = fd, rsi = cstr) -> rax = 0 / <0
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdx, r8, r9, r10, r11
io_write_str:
    testq %rsi, %rsi
    jz .Lws_empty
    pushq %rbx
    pushq %r12
    movq %rdi, %rbx              # fd
    movq %rsi, %r12              # cstr
    movq %rsi, %rdi
    call str_len
    movq %rbx, %rdi
    movq %r12, %rsi
    movq %rax, %rdx
    call io_write_bytes
    popq %r12
    popq %rbx
    ret
.Lws_empty:
    xorl %eax, %eax
    ret

# io_write_char(rdi = fd, rsi = byte_val) -> rax = 0 / <0
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdx, r8, r9, r10, r11
io_write_char:
    subq $16, %rsp
    movb %sil, (%rsp)
    movq %rsp, %rsi
    movl $1, %edx
    call io_write_bytes
    addq $16, %rsp
    ret

# io_write_repeat(rdi = fd, rsi = byte_val, rdx = count) -> rax = 0 / <0
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdx, r8, r9, r10, r11
io_write_repeat:
    testq %rdx, %rdx
    jz .Lwr_done
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp                # keep 16-byte stack alignment
    movq %rdi, %rbx              # fd
    movzbl %sil, %r12d           # fill byte
    movq %rdx, %r13              # remaining
.Lwr_chunk:
    movq %r13, %rcx
    cmpq $256, %rcx
    jbe .Lwr_fill
    movl $256, %ecx
.Lwr_fill:
    movq %rcx, %r14              # chunk len (callee-saved across io_write_bytes!)
    leaq io_scratch_buf(%rip), %rdi
    movl %r12d, %eax
    rep stosb
    movq %rbx, %rdi
    leaq io_scratch_buf(%rip), %rsi
    movq %r14, %rdx
    call io_write_bytes
    subq %r14, %r13
    jnz .Lwr_chunk
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
.Lwr_done:
    xorl %eax, %eax
    ret

# io_write_u64(rdi = fd, rsi = value) -> rax = 0 / <0
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdx, r8, r9, r10, r11
io_write_u64:
    subq $40, %rsp
    leaq 32(%rsp), %r8           # end of buffer
    movq %r8, %rcx
    movq %rsi, %rax
    movl $10, %r9d
    testq %rax, %rax
    jnz .Lwu_loop
    decq %rcx
    movb $'0', (%rcx)
    jmp .Lwu_emit
.Lwu_loop:
    testq %rax, %rax
    jz .Lwu_emit
    xorl %edx, %edx
    divq %r9
    addb $'0', %dl
    decq %rcx
    movb %dl, (%rcx)
    jmp .Lwu_loop
.Lwu_emit:
    movq %rcx, %rsi
    movq %r8, %rdx
    subq %rcx, %rdx
    call io_write_bytes
    addq $40, %rsp
    ret

# io_write_i64(rdi = fd, rsi = signed_value) -> rax = 0 / <0
# Handles 0, negative numbers, and INT64_MIN safely.
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdx, r8, r9, r10, r11
io_write_i64:
    testq %rsi, %rsi
    jns io_write_u64
    pushq %rbx
    pushq %r12
    movq %rdi, %rbx
    movq %rsi, %r12
    movl $'-', %esi
    call io_write_char
    movq %rbx, %rdi
    movq %r12, %rsi
    negq %rsi                    # INT64_MIN wraps to 2^63 unsigned (correct for u64!)
    call io_write_u64
    popq %r12
    popq %rbx
    ret

# io_write_u64_pad(rdi = fd, rsi = value, rdx = width) -> rax = 0 / <0
# Right-aligns unsigned decimal inside `width` spaces.
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdx, r8, r9, r10, r11
io_write_u64_pad:
    pushq %rbx
    pushq %r12
    pushq %r13
    subq $48, %rsp               # 16-byte aligned (3 pushes = 24 + 48 = 72; ret = 8 -> 80)
    movq %rdi, %rbx              # fd
    movq %rdx, %r12              # min width

    leaq 40(%rsp), %r8
    movq %r8, %rcx
    movq %rsi, %rax
    movl $10, %r9d
    testq %rax, %rax
    jnz .Lwup_loop
    decq %rcx
    movb $'0', (%rcx)
    jmp .Lwup_pad
.Lwup_loop:
    testq %rax, %rax
    jz .Lwup_pad
    xorl %edx, %edx
    divq %r9
    addb $'0', %dl
    decq %rcx
    movb %dl, (%rcx)
    jmp .Lwup_loop
.Lwup_pad:
    movq %rcx, %r13              # digits ptr
    movq %r8, %r9
    subq %rcx, %r9               # digits len
    cmpq %r12, %r9
    jae .Lwup_emit
    movq %r12, %rdx
    subq %r9, %rdx               # pad spaces
    movq %r9, 0(%rsp)            # save digits len
    movq %rbx, %rdi
    movl $' ', %esi
    call io_write_repeat
    movq 0(%rsp), %r9
.Lwup_emit:
    movq %rbx, %rdi
    movq %r13, %rsi
    movq %r9, %rdx
    call io_write_bytes
    addq $48, %rsp
    popq %r13
    popq %r12
    popq %rbx
    ret

# io_write_hex64(rdi = fd, rsi = value) -> rax = 0 / <0
# Always writes "0x" followed by 16 lowercase hex digits.
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdx, r8, r9, r10, r11
io_write_hex64:
    subq $40, %rsp
    movb $'0', 0(%rsp)
    movb $'x', 1(%rsp)
    leaq hex_digits(%rip), %r8
    movl $15, %ecx
.Lwh_loop:
    movq %rsi, %rax
    andl $0x0f, %eax
    movzbl (%r8, %rax, 1), %r9d
    movb %r9b, 2(%rsp, %rcx, 1)
    shrq $4, %rsi
    decl %ecx
    jns .Lwh_loop
    movq %rsp, %rsi
    movl $18, %edx
    call io_write_bytes
    addq $40, %rsp
    ret

# ---------------------------------------------------------------------------
# String & memory helpers
# ---------------------------------------------------------------------------

# str_len(rdi = cstr) -> rax = length (excluding NUL)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx
str_len:
    xorl %eax, %eax
    testq %rdi, %rdi
    jz .Lsl_done
.Lsl_loop:
    cmpb $0, (%rdi, %rax, 1)
    je .Lsl_done
    incq %rax
    jmp .Lsl_loop
.Lsl_done:
    ret

# str_eq(rdi = a_cstr, rsi = b_cstr) -> rax = 1 if equal, else 0
# preserves: rbx, rbp, r12-r15 | clobbers: rcx
str_eq:
    xorl %ecx, %ecx
.Lse_loop:
    movzbl (%rdi, %rcx, 1), %eax
    cmpb (%rsi, %rcx, 1), %al
    jne .Lse_no
    testb %al, %al
    jz .Lse_yes
    incq %rcx
    jmp .Lse_loop
.Lse_yes:
    movl $1, %eax
    ret
.Lse_no:
    xorl %eax, %eax
    ret

# mem_eq(rdi = a_ptr, rsi = b_ptr, rdx = len) -> rax = 1 if equal, else 0
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, r8
mem_eq:
    xorl %ecx, %ecx
.Lme_loop:
    cmpq %rdx, %rcx
    je .Lme_yes
    movzbl (%rdi, %rcx, 1), %eax
    cmpb (%rsi, %rcx, 1), %al
    jne .Lme_no
    incq %rcx
    jmp .Lme_loop
.Lme_yes:
    movl $1, %eax
    ret
.Lme_no:
    xorl %eax, %eax
    ret

# mem_copy(rdi = dst, rsi = src, rdx = len) -> void
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rsi, rdi
mem_copy:
    movq %rdx, %rcx
    rep movsb
    ret

# mem_zero(rdi = dst, rdx = len) -> void
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdi
mem_zero:
    xorl %eax, %eax
    movq %rdx, %rcx
    rep stosb
    ret

# ---------------------------------------------------------------------------
# Output assembly buffer emitters (used by Stage 8 codegen_x64.s)
# ---------------------------------------------------------------------------

# asm_emit_bytes(rdi = ptr, rsi = len) -> rax = 0 (ok) / 1 (overflow)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rdx, rsi, rdi
asm_emit_bytes:
    movq out_asm_len(%rip), %rax
    movq %rax, %rdx
    addq %rsi, %rdx
    cmpq $OUT_ASM_CAP, %rdx
    ja .Lae_ovf
    leaq out_asm_buf(%rip), %rcx
    addq %rax, %rcx
    movq %rsi, %rdx              # len
    movq %rdi, %rsi              # src
    movq %rcx, %rdi              # dst
    movq %rdx, %rcx              # count
    rep movsb
    movq out_asm_len(%rip), %rax
    addq %rdx, %rax
    movq %rax, out_asm_len(%rip)
    xorl %eax, %eax
    ret
.Lae_ovf:
    movl $1, %eax
    ret

# asm_emit_cstr(rdi = cstr) -> rax = 0 (ok) / 1 (overflow)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rdx, rsi, rdi
asm_emit_cstr:
    pushq %rbx
    movq %rdi, %rbx
    call str_len
    movq %rbx, %rdi
    movq %rax, %rsi
    call asm_emit_bytes
    popq %rbx
    ret

# asm_emit_i64(rdi = signed_val) -> rax = 0 (ok) / 1 (overflow)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rdx, rsi, rdi, r8, r9
asm_emit_i64:
    subq $40, %rsp
    movq %rdi, %rax
    xorl %r8d, %r8d              # is_neg = 0
    testq %rax, %rax
    jns .Laei_pos
    movl $1, %r8d
    negq %rax
.Laei_pos:
    leaq 32(%rsp), %r9
    movq %r9, %rcx
    movl $10, %esi
    testq %rax, %rax
    jnz .Laei_loop
    decq %rcx
    movb $'0', (%rcx)
    jmp .Laei_sign
.Laei_loop:
    testq %rax, %rax
    jz .Laei_sign
    xorl %edx, %edx
    divq %rsi
    addb $'0', %dl
    decq %rcx
    movb %dl, (%rcx)
    jmp .Laei_loop
.Laei_sign:
    testl %r8d, %r8d
    jz .Laei_emit
    decq %rcx
    movb $'-', (%rcx)
.Laei_emit:
    movq %rcx, %rdi
    movq %r9, %rsi
    subq %rcx, %rsi
    call asm_emit_bytes
    addq $40, %rsp
    ret

.section .rodata
hex_digits: .ascii "0123456789abcdef"

.section .note.GNU-stack,"",@progbits
