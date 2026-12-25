# Assay Stage-0: 64-bit Chained FNV-1a Stage ID Hashing
# Matches docs/STAGE0.md §7 exactly:
#   offset_basis = 0xcbf29ce484222325
#   prime        = 0x100000001b3
#   per byte b:  hash = (hash ^ b) * prime

.section .text

.globl hash_init, hash_bytes, hash_cstr, hash_u64

# hash_init() -> rax = FNV-1a 64-bit offset basis
# preserves: rbx, rbp, r12-r15 | clobbers: none
hash_init:
    movabsq $0xcbf29ce484222325, %rax
    ret

# hash_bytes(rdi = prev_hash, rsi = ptr, rdx = len) -> rax = new_hash
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, r8, r9
hash_bytes:
    movq %rdi, %rax
    testq %rdx, %rdx
    jz .Lhb_done
    movabsq $0x100000001b3, %r8
    xorl %ecx, %ecx
.Lhb_loop:
    movzbl (%rsi, %rcx, 1), %r9d
    xorq %r9, %rax
    imulq %r8, %rax
    incq %rcx
    cmpq %rdx, %rcx
    jb .Lhb_loop
.Lhb_done:
    ret

# hash_cstr(rdi = prev_hash, rsi = cstr) -> rax = new_hash
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, r8, r9
hash_cstr:
    movq %rdi, %rax
    testq %rsi, %rsi
    jz .Lhc_done
    movabsq $0x100000001b3, %r8
    xorl %ecx, %ecx
.Lhc_loop:
    movzbl (%rsi, %rcx, 1), %r9d
    testb %r9b, %r9b
    jz .Lhc_done
    xorq %r9, %rax
    imulq %r8, %rax
    incq %rcx
    jmp .Lhc_loop
.Lhc_done:
    ret

# hash_u64(rdi = prev_hash, rsi = value) -> rax = new_hash
# Hashes 8 bytes little-endian into prev_hash.
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, r8, r9
hash_u64:
    movq %rdi, %rax
    movabsq $0x100000001b3, %r8
    movl $8, %ecx
.Lhu_loop:
    movq %rsi, %r9
    andl $0xff, %r9d
    xorq %r9, %rax
    imulq %r8, %rax
    shrq $8, %rsi
    decl %ecx
    jnz .Lhu_loop
    ret

.section .note.GNU-stack,"",@progbits
