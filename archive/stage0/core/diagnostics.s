# Assay Stage-0: Central Error Catalog, ANSI Unicode Cards, Memory Table & Verdict Box
# Matches docs/SPEC.md §5-6 and docs/STAGE0.md §5.
# ANSI colors are ON by default. Max 16 errors + 16 warnings in static .bss.

.section .text

.globl diag_add_error, diag_add_warning
.globl diag_lookup_entry
.globl diag_print_card, diag_print_all
.globl diag_print_mem_table, diag_print_verdict

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
.equ FD_OUT,       1
.equ FD_ERR,       2

.equ DIAG_SYS,     0
.equ DIAG_CODE,    1
.equ DIAG_TYPE,    2
.equ DIAG_MEM,     3
.equ DIAG_VERDICT, 4

.equ STAGE_SKIP,   0
.equ STAGE_PASS,   1
.equ STAGE_FAIL,   2

.equ MAX_ERRORS,   16
.equ MAX_WARNINGS, 16
.equ DIAG_SIZE,    64
.equ FUNC_SIZE,    64
.equ MEM_REP_SIZE, 64

# DiagEntry offsets
.equ DE_CODE,      0
.equ DE_STAGE,     4
.equ DE_LINE,      8
.equ DE_COL,       12
.equ DE_LEN,       16
.equ DE_DETAIL,    24
.equ DE_AUX,       32

# Catalog entry layout: 24 bytes (code u32, is_warn u32, msg_ptr u64, hint_ptr u64)
.equ CAT_CODE,     0
.equ CAT_IS_WARN,  4
.equ CAT_MSG,      8
.equ CAT_HINT,     16
.equ CAT_SIZE,     24

# ---------------------------------------------------------------------------
# Public API: Recording diagnostics
# ---------------------------------------------------------------------------

# diag_add_error(edi=code, esi=stage, edx=line, ecx=col, r8d=len, r9=detail_cstr) -> void
# preserves: rbx, rbp, r12-r15 | clobbers: rax, r10, r11
diag_add_error:
    movl err_count(%rip), %eax
    cmpl $MAX_ERRORS, %eax
    jae .Ldae_ovf
    imull $DIAG_SIZE, %eax, %r10d
    leaq err_buf(%rip), %r11
    addq %r10, %r11
    movl %edi, DE_CODE(%r11)
    movl %esi, DE_STAGE(%r11)
    movl %edx, DE_LINE(%r11)
    movl %ecx, DE_COL(%r11)
    movl %r8d, DE_LEN(%r11)
    movl $0,   20(%r11)
    movq %r9,  DE_DETAIL(%r11)
    movq $0,   DE_AUX(%r11)
    incl %eax
    movl %eax, err_count(%rip)
    ret
.Ldae_ovf:
    incl err_overflow(%rip)
    ret

# diag_add_warning(edi=code, esi=stage, edx=line, ecx=col, r8d=len, r9=detail_cstr) -> void
# preserves: rbx, rbp, r12-r15 | clobbers: rax, r10, r11
diag_add_warning:
    movl warn_count(%rip), %eax
    cmpl $MAX_WARNINGS, %eax
    jae .Ldaw_ovf
    imull $DIAG_SIZE, %eax, %r10d
    leaq warn_buf(%rip), %r11
    addq %r10, %r11
    movl %edi, DE_CODE(%r11)
    movl %esi, DE_STAGE(%r11)
    movl %edx, DE_LINE(%r11)
    movl %ecx, DE_COL(%r11)
    movl %r8d, DE_LEN(%r11)
    movl $0,   20(%r11)
    movq %r9,  DE_DETAIL(%r11)
    movq $0,   DE_AUX(%r11)
    incl %eax
    movl %eax, warn_count(%rip)
    ret
.Ldaw_ovf:
    incl warn_overflow(%rip)
    ret

# diag_lookup_entry(edi=code, esi=is_warn) -> rax=msg_cstr, rdx=hint_cstr (0 if none)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, r8
diag_lookup_entry:
    leaq diag_catalog(%rip), %r8
.Ldle_loop:
    movl CAT_CODE(%r8), %ecx
    testl %ecx, %ecx
    jz .Ldle_fallback
    cmpl %edi, %ecx
    jne .Ldle_next
    cmpl CAT_IS_WARN(%r8), %esi
    jne .Ldle_next
    movq CAT_MSG(%r8), %rax
    movq CAT_HINT(%r8), %rdx
    ret
.Ldle_next:
    addq $CAT_SIZE, %r8
    jmp .Ldle_loop
.Ldle_fallback:
    leaq msg_unknown(%rip), %rax
    xorl %edx, %edx
    ret

# ---------------------------------------------------------------------------
# Internal helper: find source line (1-based) inside source_buf
# find_source_line(edi = target_line) -> rax = ptr, rdx = len (0 if not found)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, r8, r9, r10
# ---------------------------------------------------------------------------
find_source_line:
    testl %edi, %edi
    jle .Lfsl_none
    leaq source_buf(%rip), %r8
    movq source_len(%rip), %r9
    xorl %ecx, %ecx              # current byte offset
    movl $1, %r10d               # current line number
.Lfsl_seek:
    cmpl %edi, %r10d
    je .Lfsl_found
    cmpq %r9, %rcx
    jae .Lfsl_none
    cmpb $'\n', (%r8, %rcx, 1)
    jne .Lfsl_adv
    incl %r10d
.Lfsl_adv:
    incq %rcx
    jmp .Lfsl_seek
.Lfsl_found:
    leaq (%r8, %rcx, 1), %rax    # start ptr
    xorl %edx, %edx              # length
.Lfsl_len:
    cmpq %r9, %rcx
    jae .Lfsl_done
    movzbl (%r8, %rcx, 1), %r10d
    cmpb $'\n', %r10b
    je .Lfsl_done
    cmpb $'\r', %r10b
    je .Lfsl_done
    incq %rcx
    incq %rdx
    jmp .Lfsl_len
.Lfsl_done:
    ret
.Lfsl_none:
    xorl %eax, %eax
    xorl %edx, %edx
    ret

# count_u64_digits(rdi = val) -> rax = digit count (>=1)
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rdx, rsi
count_u64_digits:
    movq %rdi, %rax
    movl $1, %ecx
    movl $10, %esi
.Lcud_loop:
    cmpq $10, %rax
    jb .Lcud_done
    xorl %edx, %edx
    divq %rsi
    incl %ecx
    jmp .Lcud_loop
.Lcud_done:
    movq %rcx, %rax
    ret

# stage_name_ptr(edi = stage_id) -> rax = cstr
# preserves: rbx, rbp, r12-r15 | clobbers: none
stage_name_ptr:
    cmpl $DIAG_SYS, %edi
    je .Lsn_sys
    cmpl $DIAG_CODE, %edi
    je .Lsn_code
    cmpl $DIAG_TYPE, %edi
    je .Lsn_type
    cmpl $DIAG_MEM, %edi
    je .Lsn_mem
    leaq sname_verdict(%rip), %rax
    ret
.Lsn_sys:
    leaq sname_sys(%rip), %rax
    ret
.Lsn_code:
    leaq sname_code(%rip), %rax
    ret
.Lsn_type:
    leaq sname_type(%rip), %rax
    ret
.Lsn_mem:
    leaq sname_mem(%rip), %rax
    ret

# ---------------------------------------------------------------------------
# Diagnostic card renderer (Unicode box + ANSI + 1 context line + ^^^ + hint)
# ---------------------------------------------------------------------------

# diag_print_card(rdi = DiagEntry ptr, esi = is_warn (0=err, 1=warn)) -> void
# Writes to stderr (FD_ERR = 2).
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
diag_print_card:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp               # 6 pushes (48) + 24 + ret (8) = 80 (16-aligned)

    movq %rdi, %rbx              # rbx = DiagEntry*
    movl %esi, %r12d             # r12d = is_warn

    # Lookup catalog message + optional hint
    movl DE_CODE(%rbx), %edi
    movl %r12d, %esi
    call diag_lookup_entry
    movq %rax, %r13              # r13 = msg_cstr
    movq %rdx, %r14              # r14 = hint_cstr (may be 0)

    # Stage name ptr
    movl DE_STAGE(%rbx), %edi
    call stage_name_ptr
    movq %rax, %r15              # r15 = stage_name

    # Compute visible width for header dashes (target inner width = 62)
    # Left:  "[" + stage + "] " + "E" + 3 digits + " "
    movq %r15, %rdi
    call str_len
    movq %rax, %rbp
    addq $8, %rbp                # "[" (1) + "]" (1) + " " (1) + "E" (1) + 3 digits + " " (1)

    # Right: " " + file + ":" + line + ":" + col + " " (only if line > 0)
    movl DE_LINE(%rbx), %eax
    testl %eax, %eax
    jz .Ldpc_no_loc_w
    movq in_path_ptr(%rip), %rdi
    testq %rdi, %rdi
    jnz .Ldpc_have_path
    leaq str_no_file(%rip), %rdi
.Ldpc_have_path:
    # Use basename (everything after last '/') so long paths never blow out box width
    movq %rdi, %rax
.Ldpc_base_loop:
    movzbl (%rax), %ecx
    testb %cl, %cl
    jz .Ldpc_base_done
    cmpb $'/', %cl
    jne .Ldpc_base_next
    leaq 1(%rax), %rdi
.Ldpc_base_next:
    incq %rax
    jmp .Ldpc_base_loop
.Ldpc_base_done:
    movq %rdi, 0(%rsp)           # save basename ptr
    call str_len
    addq %rax, %rbp
    movl DE_LINE(%rbx), %edi
    call count_u64_digits
    addq %rax, %rbp
    movl DE_COL(%rbx), %edi
    call count_u64_digits
    addq %rax, %rbp
    addq $4, %rbp                # " " + ":" + ":" + " "
    jmp .Ldpc_hdr_draw
.Ldpc_no_loc_w:
    movq $0, 0(%rsp)

.Ldpc_hdr_draw:
    # Print top border: dim "╭─" + cyan "[STAGE] " + red/yellow "E###" + dim " ─── loc ─╮\n"
    movl $FD_ERR, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq box_tl_h(%rip), %rsi    # "╭─"
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_cyan(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl $'[', %esi
    call io_write_char
    movl $FD_ERR, %edi
    movq %r15, %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq str_rb_sp(%rip), %rsi   # "] "
    call io_write_str

    # Code color (yellow for warning, red for error)
    movl $FD_ERR, %edi
    testl %r12d, %r12d
    jnz .Ldpc_warn_col
    leaq ansi_red(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl $'E', %esi
    call io_write_char
    jmp .Ldpc_code_num
.Ldpc_warn_col:
    leaq ansi_yellow(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl $'W', %esi
    call io_write_char
.Ldpc_code_num:
    # Always zero-pad to 3 digits (e.g., E001, E203, W301)
    movl DE_CODE(%rbx), %eax
    cmpl $10, %eax
    jae .Ldpc_pad1
    movl $FD_ERR, %edi
    movl $'0', %esi
    call io_write_char
    movl $FD_ERR, %edi
    movl $'0', %esi
    call io_write_char
    jmp .Ldpc_emit_num
.Ldpc_pad1:
    cmpl $100, %eax
    jae .Ldpc_emit_num
    movl $FD_ERR, %edi
    movl $'0', %esi
    call io_write_char
.Ldpc_emit_num:
    movl $FD_ERR, %edi
    movl DE_CODE(%rbx), %esi
    call io_write_u64

    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl $' ', %esi
    call io_write_char

    # Fill dashes (62 - visible_used, minimum 2)
    movq $62, %rdx
    subq %rbp, %rdx
    cmpq $2, %rdx
    jge .Ldpc_dash_ok
    movl $2, %edx
.Ldpc_dash_ok:
    # Save exact bottom inner dash count in %rbp so bottom border always matches top
    addq %rdx, %rbp
    addq $2, %rbp
    movl $FD_ERR, %edi
    leaq box_h(%rip), %rsi       # UTF-8 "─" repeated rdx times
    call .Lwrite_utf8_repeat

    # Optional location: " file:line:col "
    movq 0(%rsp), %rax
    testq %rax, %rax
    jz .Ldpc_hdr_end
    movl $FD_ERR, %edi
    movl $' ', %esi
    call io_write_char
    movl $FD_ERR, %edi
    movq 0(%rsp), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl $':', %esi
    call io_write_char
    movl $FD_ERR, %edi
    movl DE_LINE(%rbx), %esi
    call io_write_u64
    movl $FD_ERR, %edi
    movl $':', %esi
    call io_write_char
    movl $FD_ERR, %edi
    movl DE_COL(%rbx), %esi
    call io_write_u64
    movl $FD_ERR, %edi
    movl $' ', %esi
    call io_write_char
.Ldpc_hdr_end:
    movl $FD_ERR, %edi
    leaq box_h_tr(%rip), %rsi    # "─╮\n"
    call io_write_str

    # Message line: "│  " + bold msg + "\n"
    call .Lcard_bar
    movl $FD_ERR, %edi
    leaq ansi_bold(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movq %r13, %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl $'\n', %esi
    call io_write_char

    # Source snippet (if line > 0 and source_len > 0)
    movl DE_LINE(%rbx), %eax
    testl %eax, %eax
    jz .Ldpc_hint
    cmpq $0, source_len(%rip)
    je .Ldpc_hint

    # Blank gutter separator line
    call .Lcard_bar_nl

    # Context line (line - 1 if > 1)
    movl DE_LINE(%rbx), %eax
    cmpl $1, %eax
    jbe .Ldpc_target_line
    decl %eax
    movl %eax, 8(%rsp)           # ctx line number
    movl %eax, %edi
    call find_source_line
    testq %rdx, %rdx
    jz .Ldpc_target_line
    movq %rax, 16(%rsp)          # ctx ptr
    movq %rdx, 0(%rsp)           # ctx len (overwrite saved path, no longer needed)

    movl $FD_ERR, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq box_v_sp(%rip), %rsi    # "│ "
    call io_write_str
    movl $FD_ERR, %edi
    movl 8(%rsp), %esi
    movl $3, %edx
    call io_write_u64_pad
    movl $FD_ERR, %edi
    leaq str_gutter(%rip), %rsi  # " │ "
    call io_write_str
    movl $FD_ERR, %edi
    movq 16(%rsp), %rsi
    movq 0(%rsp), %rdx
    call io_write_bytes
    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl $'\n', %esi
    call io_write_char

.Ldpc_target_line:
    movl DE_LINE(%rbx), %edi
    call find_source_line
    testq %rax, %rax
    jz .Ldpc_hint
    movq %rax, 16(%rsp)
    movq %rdx, 0(%rsp)

    movl $FD_ERR, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq box_v_sp(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_bold(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl DE_LINE(%rbx), %esi
    movl $3, %edx
    call io_write_u64_pad
    movl $FD_ERR, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq str_gutter(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movq 16(%rsp), %rsi
    movq 0(%rsp), %rdx
    call io_write_bytes
    movl $FD_ERR, %edi
    movl $'\n', %esi
    call io_write_char

    # Underline row: "│     │ " + (col-1) spaces + colored "^"*len + optional detail
    movl $FD_ERR, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq box_v_pad(%rip), %rsi   # "│     │ "
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str

    movl DE_COL(%rbx), %edx
    testl %edx, %edx
    jz .Ldpc_caret_go
    decl %edx
    movl $FD_ERR, %edi
    movl $' ', %esi
    call io_write_repeat
.Ldpc_caret_go:
    movl $FD_ERR, %edi
    testl %r12d, %r12d
    jnz .Ldpc_caret_warn
    leaq ansi_red(%rip), %rsi
    jmp .Ldpc_caret_col
.Ldpc_caret_warn:
    leaq ansi_yellow(%rip), %rsi
.Ldpc_caret_col:
    call io_write_str

    movl DE_LEN(%rbx), %edx
    testl %edx, %edx
    jnz .Ldpc_caret_len
    movl $1, %edx
.Ldpc_caret_len:
    movl $FD_ERR, %edi
    movl $'^', %esi
    call io_write_repeat

    # Optional inline detail text right next to carets
    movq DE_DETAIL(%rbx), %rax
    testq %rax, %rax
    jz .Ldpc_caret_end
    movl $FD_ERR, %edi
    leaq str_3sp(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movq DE_DETAIL(%rbx), %rsi
    call io_write_str
.Ldpc_caret_end:
    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl $'\n', %esi
    call io_write_char

.Ldpc_hint:
    # Optional hint line
    testq %r14, %r14
    jz .Ldpc_bottom
    call .Lcard_bar_nl
    call .Lcard_bar
    movl $FD_ERR, %edi
    leaq ansi_cyan(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq str_hint_lbl(%rip), %rsi # "hint: "
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movq %r14, %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl $'\n', %esi
    call io_write_char

.Ldpc_bottom:
    movl $FD_ERR, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq box_bl(%rip), %rsi      # "╰"
    call io_write_str
    movl $FD_ERR, %edi
    leaq box_h(%rip), %rsi
    movq %rbp, %rdx
    call .Lwrite_utf8_repeat
    movl $FD_ERR, %edi
    leaq box_br_nl(%rip), %rsi   # "╯\n"
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str

    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# Local tiny helpers for diag_print_card
.Lcard_bar:
    movl $FD_ERR, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq box_v_2sp(%rip), %rsi   # "│  "
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    jmp io_write_str

.Lcard_bar_nl:
    movl $FD_ERR, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    leaq box_v_nl(%rip), %rsi    # "│\n"
    call io_write_str
    movl $FD_ERR, %edi
    leaq ansi_reset(%rip), %rsi
    jmp io_write_str

# .Lwrite_utf8_repeat(edi = fd, rsi = utf8_cstr, rdx = count)
.Lwrite_utf8_repeat:
    testq %rdx, %rdx
    jle .Lwur_done
    pushq %rbx
    pushq %r12
    pushq %r13
    movq %rdi, %rbx
    movq %rsi, %r12
    movq %rdx, %r13
.Lwur_loop:
    movq %rbx, %rdi
    movq %r12, %rsi
    call io_write_str
    decq %r13
    jnz .Lwur_loop
    popq %r13
    popq %r12
    popq %rbx
.Lwur_done:
    ret

# ---------------------------------------------------------------------------
# diag_print_all() -> prints all errors, overflow note, all warnings, overflow note
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
# ---------------------------------------------------------------------------
diag_print_all:
    pushq %rbx
    pushq %r12
    subq $8, %rsp                # 16-byte aligned

    xorl %ebx, %ebx
    movl err_count(%rip), %r12d
.Ldpa_err_loop:
    cmpl %r12d, %ebx
    jae .Ldpa_err_ovf
    imull $DIAG_SIZE, %ebx, %eax
    leaq err_buf(%rip), %rdi
    addq %rax, %rdi
    xorl %esi, %esi              # is_warn = 0
    call diag_print_card
    incl %ebx
    jmp .Ldpa_err_loop
.Ldpa_err_ovf:
    movl err_overflow(%rip), %eax
    testl %eax, %eax
    jz .Ldpa_warn_start
    movl $FD_ERR, %edi
    leaq str_more_pre(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl err_overflow(%rip), %esi
    call io_write_u64
    movl $FD_ERR, %edi
    leaq str_more_err(%rip), %rsi
    call io_write_str

.Ldpa_warn_start:
    xorl %ebx, %ebx
    movl warn_count(%rip), %r12d
.Ldpa_warn_loop:
    cmpl %r12d, %ebx
    jae .Ldpa_warn_ovf
    imull $DIAG_SIZE, %ebx, %eax
    leaq warn_buf(%rip), %rdi
    addq %rax, %rdi
    movl $1, %esi                # is_warn = 1
    call diag_print_card
    incl %ebx
    jmp .Ldpa_warn_loop
.Ldpa_warn_ovf:
    movl warn_overflow(%rip), %eax
    testl %eax, %eax
    jz .Ldpa_done
    movl $FD_ERR, %edi
    leaq str_more_pre(%rip), %rsi
    call io_write_str
    movl $FD_ERR, %edi
    movl warn_overflow(%rip), %esi
    call io_write_u64
    movl $FD_ERR, %edi
    leaq str_more_warn(%rip), %rsi
    call io_write_str
.Ldpa_done:
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# diag_print_mem_table() -> prints per-function byte accounting table to stdout
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
# ---------------------------------------------------------------------------
diag_print_mem_table:
    movl func_count(%rip), %eax
    testl %eax, %eax
    jz .Ldmt_done
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15                   # 5 pushes (40) + ret (8) = 48 (16-aligned)

    # Compute dynamic Function column width: max(12, max(name_len))
    movl $12, %r15d
    xorl %ebx, %ebx
    movl func_count(%rip), %r12d
.Ldmt_w_loop:
    cmpl %r12d, %ebx
    jae .Ldmt_w_done
    imull $FUNC_SIZE, %ebx, %eax
    leaq func_buf(%rip), %rcx
    movl 36(%rcx, %rax, 1), %eax # name_len
    cmpl %r15d, %eax
    jbe .Ldmt_w_next
    movl %eax, %r15d
.Ldmt_w_next:
    incl %ebx
    jmp .Ldmt_w_loop
.Ldmt_w_done:

    # Header: "\n  Function" + (col_w - 8) spaces + " │ Alloc   │ Used    │ Pad     │ Stack\n"
    movl $FD_OUT, %edi
    leaq mt_hdr_left(%rip), %rsi
    call io_write_str
    movl %r15d, %edx
    subl $8, %edx                # len("Function") = 8
    movl $FD_OUT, %edi
    movl $' ', %esi
    call io_write_repeat
    movl $FD_OUT, %edi
    leaq mt_hdr_right(%rip), %rsi
    call io_write_str

    # Separator: dim "  " + (col_w + 1) "─" + "┼─────────┼─────────┼─────────┼──────────────────────\n"
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq str_2sp(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq box_h(%rip), %rsi
    movl %r15d, %edx
    incl %edx
    call .Lwrite_utf8_repeat
    movl $FD_OUT, %edi
    leaq mt_sep_right(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str

    xorl %ebx, %ebx
    movl func_count(%rip), %r12d
.Ldmt_loop:
    cmpl %r12d, %ebx
    jae .Ldmt_end
    imull $FUNC_SIZE, %ebx, %eax
    leaq func_buf(%rip), %r13
    addq %rax, %r13
    imull $MEM_REP_SIZE, %ebx, %eax
    leaq mem_report_buf(%rip), %r14
    addq %rax, %r14

    # Function name (padded dynamically to col_w = %r15d)
    movl $FD_OUT, %edi
    leaq str_2sp(%rip), %rsi
    call io_write_str
    movl 32(%r13), %eax          # name_off
    movl 36(%r13), %edx          # name_len
    leaq source_buf(%rip), %rsi
    addq %rax, %rsi
    movl $FD_OUT, %edi
    call io_write_bytes
    movl %r15d, %edx
    subl 36(%r13), %edx
    jle .Ldmt_c1
    movl $FD_OUT, %edi
    movl $' ', %esi
    call io_write_repeat
.Ldmt_c1:
    call .Lmt_bar
    movl $FD_OUT, %edi
    movl 0(%r14), %esi           # alloc_bytes
    movl $5, %edx
    call io_write_u64_pad
    movl $FD_OUT, %edi
    leaq str_bytes_sfx(%rip), %rsi
    call io_write_str

    call .Lmt_bar
    movl $FD_OUT, %edi
    movl 4(%r14), %esi           # used_bytes
    movl $5, %edx
    call io_write_u64_pad
    movl $FD_OUT, %edi
    leaq str_bytes_sfx(%rip), %rsi
    call io_write_str

    call .Lmt_bar
    movl $FD_OUT, %edi
    movl 8(%r14), %esi           # pad_bytes
    movl $5, %edx
    call io_write_u64_pad
    movl $FD_OUT, %edi
    leaq str_bytes_sfx(%rip), %rsi
    call io_write_str

    call .Lmt_bar
    movl 16(%r14), %eax          # is_recursive
    testl %eax, %eax
    jnz .Ldmt_rec
    movl $FD_OUT, %edi
    leaq ansi_green(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq mt_bounded(%rip), %rsi
    call io_write_str
    jmp .Ldmt_nl
.Ldmt_rec:
    movl $FD_OUT, %edi
    leaq ansi_yellow(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq mt_unbounded(%rip), %rsi
    call io_write_str
.Ldmt_nl:
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    movl $'\n', %esi
    call io_write_char

    incl %ebx
    jmp .Ldmt_loop
.Ldmt_end:
    movl $FD_OUT, %edi
    movl $'\n', %esi
    call io_write_char
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
.Ldmt_done:
    ret

.Lmt_bar:
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq str_gutter(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    jmp io_write_str

# ---------------------------------------------------------------------------
# diag_print_verdict(edi = emitted_flag (0/1)) -> always prints Final Verdict Box
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
# ---------------------------------------------------------------------------
diag_print_verdict:
    pushq %rbx
    subq $16, %rsp               # 1 push (8) + 16 + ret (8) = 32 (16-aligned)
    movl %edi, %ebx              # emitted_flag

    # Top banner
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_top(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str

    # Row 1: CODE CHECKER
    leaq vb_r1(%rip), %rdi
    movl stage1_status(%rip), %esi
    leaq id1_lbl(%rip), %rdx
    movq id1_val(%rip), %rcx
    call .Lvb_row_id

    # Row 2: TYPE CHECKER
    leaq vb_r2(%rip), %rdi
    movl stage2_status(%rip), %esi
    leaq id2_lbl(%rip), %rdx
    movq id2_val(%rip), %rcx
    call .Lvb_row_id

    # Row 3: IR LOWERING
    leaq vb_r3(%rip), %rdi
    movl stage3_status(%rip), %esi
    call .Lvb_row_ir

    # Row 4: MEMORY CHECKER
    leaq vb_r4(%rip), %rdi
    movl stage4_status(%rip), %esi
    leaq id3_lbl(%rip), %rdx
    movq id3_val(%rip), %rcx
    call .Lvb_row_id

    # Row 5: FINAL VERDICT
    leaq vb_r5(%rip), %rdi
    movl stage5_status(%rip), %esi
    call .Lvb_row_audit

    # Divider
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_mid(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str

    # Final RESULT line
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_bar_sp(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str

    movl verdict_ok(%rip), %eax
    testl %eax, %eax
    jz .Ldpv_rej
    movl $FD_OUT, %edi
    leaq ansi_green(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_res_ok(%rip), %rsi
    call io_write_str
    jmp .Ldpv_counts
.Ldpv_rej:
    movl $FD_OUT, %edi
    leaq ansi_red(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_res_fail(%rip), %rsi
    call io_write_str
.Ldpv_counts:
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq str_gutter(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str

    # "N err, M warn"
    movl $FD_OUT, %edi
    movl err_count(%rip), %esi
    addl err_overflow(%rip), %esi
    movl $2, %edx
    call io_write_u64_pad
    movl $FD_OUT, %edi
    leaq vb_err_lbl(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    movl warn_count(%rip), %esi
    addl warn_overflow(%rip), %esi
    movl $2, %edx
    call io_write_u64_pad
    movl $FD_OUT, %edi
    leaq vb_warn_lbl(%rip), %rsi
    call io_write_str

    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq str_gutter(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str

    testl %ebx, %ebx
    jz .Ldpv_no_out
    movl $FD_OUT, %edi
    leaq vb_emitted(%rip), %rsi
    call io_write_str
    jmp .Ldpv_bot
.Ldpv_no_out:
    movl $FD_OUT, %edi
    leaq vb_no_out(%rip), %rsi
    call io_write_str
.Ldpv_bot:
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_bot(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str

    addq $16, %rsp
    popq %rbx
    ret

# .Lvb_status_badge(esi = status) -> writes colored 4-char badge + "  │ "
.Lvb_status_badge:
    cmpl $STAGE_PASS, %esi
    je .Lvsb_pass
    cmpl $STAGE_FAIL, %esi
    je .Lvsb_fail
    movl $FD_OUT, %edi
    leaq ansi_yellow(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_st_skip(%rip), %rsi
    call io_write_str
    jmp .Lvsb_end
.Lvsb_pass:
    movl $FD_OUT, %edi
    leaq ansi_green(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_st_pass(%rip), %rsi
    call io_write_str
    jmp .Lvsb_end
.Lvsb_fail:
    movl $FD_OUT, %edi
    leaq ansi_red(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_st_fail(%rip), %rsi
    call io_write_str
.Lvsb_end:
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq str_gutter(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    jmp io_write_str

# .Lvb_row_id(rdi=label, esi=status, rdx=id_lbl, rcx=id_val)
.Lvb_row_id:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp
    movq %rdi, %rbx
    movl %esi, %r12d
    movq %rdx, %r13
    movq %rcx, %r14

    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_bar_sp(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_cyan(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    movq %rbx, %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq str_gutter(%rip), %rsi
    call io_write_str
    movl %r12d, %esi
    call .Lvb_status_badge

    cmpl $STAGE_PASS, %r12d
    jne .Lvri_dash
    movl $FD_OUT, %edi
    leaq ansi_cyan(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    movq %r13, %rsi
    call io_write_str
    movl $FD_OUT, %edi
    movq %r14, %rsi
    call io_write_hex64
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_id_pad_ok(%rip), %rsi
    call io_write_str
    jmp .Lvri_end
.Lvri_dash:
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_dash_pad(%rip), %rsi
    call io_write_str
.Lvri_end:
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_end_bar(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str

    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# .Lvb_row_ir(rdi=label, esi=status)
.Lvb_row_ir:
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    movq %rdi, %rbx
    movl %esi, %r12d

    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_bar_sp(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_cyan(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    movq %rbx, %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq str_gutter(%rip), %rsi
    call io_write_str
    movl %r12d, %esi
    call .Lvb_status_badge

    cmpl $STAGE_PASS, %r12d
    jne .Lvr_ir_dash
    movl $FD_OUT, %edi
    movl ir_count(%rip), %esi
    movl $5, %edx
    call io_write_u64_pad
    movl $FD_OUT, %edi
    leaq vb_ir_ops(%rip), %rsi
    call io_write_str
    jmp .Lvr_ir_end
.Lvr_ir_dash:
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_dash_pad(%rip), %rsi
    call io_write_str
.Lvr_ir_end:
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_end_bar(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

# .Lvb_row_audit(rdi=label, esi=status)
.Lvb_row_audit:
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    movq %rdi, %rbx
    movl %esi, %r12d

    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_bar_sp(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_cyan(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    movq %rbx, %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq str_gutter(%rip), %rsi
    call io_write_str
    movl %r12d, %esi
    call .Lvb_status_badge

    cmpl $STAGE_PASS, %r12d
    je .Lva_ok
    cmpl $STAGE_FAIL, %r12d
    je .Lva_fail
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_dash_pad(%rip), %rsi
    call io_write_str
    jmp .Lva_end
.Lva_ok:
    movl $FD_OUT, %edi
    leaq vb_audit_ok(%rip), %rsi
    call io_write_str
    jmp .Lva_end
.Lva_fail:
    movl $FD_OUT, %edi
    leaq vb_audit_fail(%rip), %rsi
    call io_write_str
.Lva_end:
    movl $FD_OUT, %edi
    leaq ansi_dim(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq vb_end_bar(%rip), %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq ansi_reset(%rip), %rsi
    call io_write_str
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Read-only strings: ANSI palette, Unicode box art, central error catalog
# ---------------------------------------------------------------------------
.section .rodata

ansi_reset:  .asciz "\033[0m"
ansi_bold:   .asciz "\033[1m"
ansi_dim:    .asciz "\033[2m"
ansi_red:    .asciz "\033[1;31m"
ansi_green:  .asciz "\033[1;32m"
ansi_yellow: .asciz "\033[1;33m"
ansi_cyan:   .asciz "\033[1;36m"

box_tl_h:    .asciz "╭─"
box_h:       .asciz "─"
box_h_tr:    .asciz "─╮\n"
box_v_sp:    .asciz "│ "
box_v_2sp:   .asciz "│  "
box_v_pad:   .asciz "│     │ "
box_v_nl:    .asciz "│\n"
box_bl:      .asciz "╰"
box_br_nl:   .asciz "╯\n"

str_rb_sp:     .asciz "] "
str_gutter:    .asciz " │ "
str_2sp:       .asciz "  "
str_3sp:       .asciz "   "
str_hint_lbl:  .asciz "hint: "
str_no_file:   .asciz "<input>"
str_bytes_sfx: .asciz " B"
str_more_pre:  .asciz "... and "
str_more_err:  .asciz " more error(s) suppressed\n"
str_more_warn: .asciz " more warning(s) suppressed\n"

sname_sys:     .asciz "SYSTEM"
sname_code:    .asciz "CODE CHECKER"
sname_type:    .asciz "TYPE CHECKER"
sname_mem:     .asciz "MEMORY CHECKER"
sname_verdict: .asciz "FINAL VERDICT"

# Memory table strings (Function column width is computed dynamically)
mt_hdr_left:  .asciz "\n  Function"
mt_hdr_right: .asciz " │ Alloc   │ Used    │ Pad     │ Stack\n"
mt_sep_right: .asciz "┼─────────┼─────────┼─────────┼──────────────────────\n"
mt_bounded:   .asciz "BOUNDED"
mt_unbounded: .asciz "UNBOUNDED (recursion)"

# Verdict box strings (inner width = 62 visible chars)
vb_top:       .asciz "╔═══════════════════ ASSAY FINAL VERDICT ════════════════════╗\n"
vb_mid:       .asciz "╠════════════════════════════════════════════════════════════╣\n"
vb_bot:       .asciz "╚════════════════════════════════════════════════════════════╝\n"
vb_bar_sp:    .asciz "║  "
vb_end_bar:   .asciz " ║\n"
vb_r1:        .asciz "1. CODE CHECKER   "
vb_r2:        .asciz "2. TYPE CHECKER   "
vb_r3:        .asciz "3. IR LOWERING    "
vb_r4:        .asciz "4. MEMORY CHECKER "
vb_r5:        .asciz "5. FINAL VERDICT  "
vb_st_pass:   .asciz "PASS"
vb_st_fail:   .asciz "FAIL"
vb_st_skip:   .asciz "SKIP"
id1_lbl:      .asciz "ID1: "
id2_lbl:      .asciz "ID2: "
id3_lbl:      .asciz "ID3: "
vb_id_pad_ok: .asciz "      "
vb_ir_ops:    .asciz " ops                    "
vb_audit_ok:  .asciz "chain + IR audit verified    "
vb_audit_fail:.asciz "blocked before codegen       "
vb_dash_pad:  .asciz "—                            "
vb_res_ok:    .asciz "RESULT: APPROVED  "
vb_res_fail:  .asciz "RESULT: REJECTED  "
vb_err_lbl:   .asciz " err, "
vb_warn_lbl:  .asciz " warn "
vb_emitted:   .asciz "emitted .s        ║\n"
vb_no_out:    .asciz "no output         ║\n"

# ---------------------------------------------------------------------------
# Central error / warning catalog (matches docs/SPEC.md §5)
# ---------------------------------------------------------------------------
msg_unknown: .asciz "unspecified diagnostic"

m_e001: .asciz "invalid CLI arguments or unreadable input file"
h_e001: .asciz "usage: assay0 <input.asy> <output.s> [--dump-ir] [--test-tamper-ir]"
m_e002: .asciz "source file exceeds 1048576-byte stage0 buffer limit"
h_e002: .asciz "split or shorten the input file to fit under 1 MB"
m_e003: .asciz "static stage0 compiler table capacity exceeded"

m_e101: .asciz "unexpected or invalid character"
h_e101: .asciz "strings and non-ASCII symbols are not in v0.2"
m_e102: .asciz "unexpected token or syntax error"
m_e103: .asciz "missing semicolon ';'"
h_e103: .asciz "every statement in Assay must end with ';'"
m_e104: .asciz "missing '(' or ')'"
h_e104: .asciz "conditions in 'if' and 'while' must be wrapped in '( )'"
m_e105: .asciz "missing '{' or '}'"
h_e105: .asciz "blocks in functions, 'if', 'else', and 'while' require '{ }'"
m_e106: .asciz "missing initial value in variable declaration"
h_e106: .asciz "Assay requires both type and value: var x: i64 = 0;"
m_e107: .asciz "missing required entry point 'function main(): i64'"
h_e107: .asciz "add: function main(): i64 { return 0; }"
m_e108: .asciz "duplicate symbol name in the same scope"
m_e109: .asciz "undefined variable or function"
m_e110: .asciz "'break' or 'continue' used outside a 'while' loop"
m_e111: .asciz "non-void function may finish without returning a value"
h_e111: .asciz "ensure every branch ends with 'return <expr>;'"
m_e112: .asciz "too many function parameters (max 6 in v0.2)"
m_e113: .asciz "identifier too long (> 31 bytes) or integer literal overflow"
m_e114: .asciz "'function main' must take zero parameters and return 'i64'"
h_e114: .asciz "signature must be exactly: function main(): i64"
m_e115: .asciz "missing '[' or ']'"
m_e116: .asciz "invalid array length (must be positive constant >= 1)"
m_e117: .asciz "nested arrays or array parameters/returns are not allowed in v0.2"
m_e118: .asciz "invalid array initializer"

m_e201: .asciz "condition in 'if' or 'while' must have type 'bool'"
h_e201: .asciz "use a comparison like 'x > 0' instead of an integer"
m_e202: .asciz "operand type mismatch for operator"
m_e203: .asciz "cannot reassign immutable 'const' variable"
h_e203: .asciz "declare the variable with 'var' if it needs to change"
m_e204: .asciz "integer literal out of range for type 'u8'"
h_e204: .asciz "use a value in 0..255, or change the type to 'i64'"
m_e205: .asciz "'void' cannot be used as a variable or parameter type"
m_e206: .asciz "function call argument count does not match signature"
m_e207: .asciz "function call argument type does not match signature"
m_e208: .asciz "return value type does not match function signature"
m_e209: .asciz "'write(x);' requires an argument of type 'i64'"
h_e209: .asciz "only 'i64' values are supported by write()"
m_e210: .asciz "assigned expression type does not match variable type"
m_e211: .asciz "'void' function call cannot be used as a value"
m_e212: .asciz "return value presence does not match function return type"
h_e212: .asciz "non-void functions need 'return <expr>;'; void uses 'return;'"
m_e213: .asciz "array element type cannot be 'void'"
m_e214: .asciz "array initializer length does not match declared length"
m_e215: .asciz "array initializer element type does not match array element type"
m_e216: .asciz "array index must have type 'i64'"
m_e217: .asciz "cannot index non-array symbol or use array name as a value"
m_e218: .asciz "cannot assign to element of immutable 'const' array"
m_e219: .asciz "built-in function argument count or type mismatch"

m_e301: .asciz "constant division by zero detected"
m_e302: .asciz "constant modulo by zero detected"
m_e303: .asciz "stack slot index out of bounds"
m_e304: .asciz "function stack frame exceeds 65536-byte safety limit"
m_e305: .asciz "constant array index out of bounds"
m_e306: .asciz "static array total .bss size exceeds safety limit"
m_w301: .asciz "unused variable wastes stack frame bytes"
h_w301: .asciz "remove this variable or read it in an expression"

m_e401: .asciz "stage ID chain mismatch (skipped, reordered, or tampered artifact)"
h_e401: .asciz "IR or metadata changed after an earlier checker signed it"
m_e402: .asciz "IR jump target label missing inside function"
m_e403: .asciz "IR stack slot index exceeds function frame_slots"
m_e404: .asciz "IR instruction operand type mismatch"
m_e405: .asciz "non-void function missing terminal OP_RET in IR"
m_e406: .asciz "disallowed opcode or syscall detected in IR"
m_e407: .asciz "function stack frame exceeds 65536-byte verdict cap"
m_e408: .asciz "invalid array id or out-of-bounds static array in IR"

.align 8
diag_catalog:
    # code, is_warn, msg_ptr, hint_ptr
    .long 1,   0; .quad m_e001, h_e001
    .long 2,   0; .quad m_e002, h_e002
    .long 3,   0; .quad m_e003, 0

    .long 101, 0; .quad m_e101, h_e101
    .long 102, 0; .quad m_e102, 0
    .long 103, 0; .quad m_e103, h_e103
    .long 104, 0; .quad m_e104, h_e104
    .long 105, 0; .quad m_e105, h_e105
    .long 106, 0; .quad m_e106, h_e106
    .long 107, 0; .quad m_e107, h_e107
    .long 108, 0; .quad m_e108, 0
    .long 109, 0; .quad m_e109, 0
    .long 110, 0; .quad m_e110, 0
    .long 111, 0; .quad m_e111, h_e111
    .long 112, 0; .quad m_e112, 0
    .long 113, 0; .quad m_e113, 0
    .long 114, 0; .quad m_e114, h_e114
    .long 115, 0; .quad m_e115, 0
    .long 116, 0; .quad m_e116, 0
    .long 117, 0; .quad m_e117, 0
    .long 118, 0; .quad m_e118, 0

    .long 201, 0; .quad m_e201, h_e201
    .long 202, 0; .quad m_e202, 0
    .long 203, 0; .quad m_e203, h_e203
    .long 204, 0; .quad m_e204, h_e204
    .long 205, 0; .quad m_e205, 0
    .long 206, 0; .quad m_e206, 0
    .long 207, 0; .quad m_e207, 0
    .long 208, 0; .quad m_e208, 0
    .long 209, 0; .quad m_e209, h_e209
    .long 210, 0; .quad m_e210, 0
    .long 211, 0; .quad m_e211, 0
    .long 212, 0; .quad m_e212, h_e212
    .long 213, 0; .quad m_e213, 0
    .long 214, 0; .quad m_e214, 0
    .long 215, 0; .quad m_e215, 0
    .long 216, 0; .quad m_e216, 0
    .long 217, 0; .quad m_e217, 0
    .long 218, 0; .quad m_e218, 0
    .long 219, 0; .quad m_e219, 0

    .long 301, 0; .quad m_e301, 0
    .long 302, 0; .quad m_e302, 0
    .long 303, 0; .quad m_e303, 0
    .long 304, 0; .quad m_e304, 0
    .long 305, 0; .quad m_e305, 0
    .long 306, 0; .quad m_e306, 0
    .long 301, 1; .quad m_w301, h_w301

    .long 401, 0; .quad m_e401, h_e401
    .long 402, 0; .quad m_e402, 0
    .long 403, 0; .quad m_e403, 0
    .long 404, 0; .quad m_e404, 0
    .long 405, 0; .quad m_e405, 0
    .long 406, 0; .quad m_e406, 0
    .long 407, 0; .quad m_e407, 0
    .long 408, 0; .quad m_e408, 0

    .long 0,   0; .quad 0, 0

.section .note.GNU-stack,"",@progbits
