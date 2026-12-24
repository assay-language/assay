# Assay Stage-0: Stage 1 — CODE CHECKER (Lexer, Parser, Scope & Structure)
# Matches docs/SPEC.md §2-5 and docs/STAGE0.md §5.
# Produces: tokens_buf, ast_buf, sym_buf, id1_val, stage1_status.
# Returns: 0 = PASS, 1 = E003 buffer overflow, 2 = E1xx rejected.

.section .text

.globl code_checker_run

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
.equ DIAG_SYS,      0
.equ DIAG_CODE,     1
.equ STAGE_PASS,    1
.equ STAGE_FAIL,    2

.equ TYPE_VOID,     0
.equ TYPE_I64,      1
.equ TYPE_U8,       2
.equ TYPE_BOOL,     3

.equ MAX_PARAMS,    6
.equ MAX_IDENT_LEN, 31

.equ TOKENS_CAP,    131072
.equ TOKEN_SIZE,    32
.equ AST_CAP,       65536
.equ AST_SIZE,      64
.equ SYM_CAP,       8192
.equ SYM_SIZE,      64

# Token offsets (32 B)
.equ TK_KIND,       0
.equ TK_LINE,       4
.equ TK_COL,        8
.equ TK_LEN,        12
.equ TK_START,      16
.equ TK_INTVAL,     24

# Token kinds
.equ TOK_EOF,       0
.equ TOK_IDENT,     1
.equ TOK_INT,       2
.equ TOK_FUNCTION,  10
.equ TOK_VAR,       11
.equ TOK_CONST,     12
.equ TOK_RETURN,    13
.equ TOK_IF,        14
.equ TOK_ELSE,      15
.equ TOK_WHILE,     16
.equ TOK_BREAK,     17
.equ TOK_CONTINUE,  18
.equ TOK_WRITE,     19
.equ TOK_TRUE,      20
.equ TOK_FALSE,     21
.equ TOK_I64,       22
.equ TOK_U8,        23
.equ TOK_BOOL,      24
.equ TOK_VOID,      25
.equ TOK_ARRAY,     26
.equ TOK_LPAREN,    40
.equ TOK_RPAREN,    41
.equ TOK_LBRACE,    42
.equ TOK_RBRACE,    43
.equ TOK_COLON,     44
.equ TOK_SEMI,      45
.equ TOK_COMMA,     46
.equ TOK_ASSIGN,    47
.equ TOK_PLUS,      48
.equ TOK_MINUS,     49
.equ TOK_STAR,      50
.equ TOK_SLASH,     51
.equ TOK_PERCENT,   52
.equ TOK_EQ,        53
.equ TOK_NE,        54
.equ TOK_LT,        55
.equ TOK_LE,        56
.equ TOK_GT,        57
.equ TOK_GE,        58
.equ TOK_AND,       59
.equ TOK_OR,        60
.equ TOK_NOT,       61
.equ TOK_LBRACKET,  62
.equ TOK_RBRACKET,  63
.equ TOK_BIT_AND,   64
.equ TOK_BIT_OR,    65
.equ TOK_BIT_XOR,   66
.equ TOK_BIT_NOT,   67
.equ TOK_SHL,       68
.equ TOK_SHR,       69

# ASTNode offsets (64 B)
.equ AN_KIND,       0
.equ AN_FLAGS,      4
.equ AN_LINE,       8
.equ AN_COL,        12
.equ AN_LEN,        16
.equ AN_TYPE,       20
.equ AN_VAL,        24
.equ AN_C0,         32
.equ AN_C1,         36
.equ AN_C2,         40
.equ AN_C3,         44
.equ AN_NEXT,       48
.equ AN_EXTRA,      56

# ASTNode kinds
.equ NODE_PROGRAM,   1
.equ NODE_FUNC,      2
.equ NODE_PARAM,     3
.equ NODE_BLOCK,     4
.equ NODE_VAR_DECL,  5
.equ NODE_ASSIGN,    6
.equ NODE_IF,        7
.equ NODE_WHILE,     8
.equ NODE_BREAK,     9
.equ NODE_CONTINUE,  10
.equ NODE_RETURN,    11
.equ NODE_WRITE,     12
.equ NODE_CALL_STMT,    13
.equ NODE_STATIC_ARRAY, 14
.equ NODE_INDEX_ASSIGN, 15
.equ NODE_INT,          20
.equ NODE_BOOL,      21
.equ NODE_IDENT,     22
.equ NODE_UNARY,     23
.equ NODE_BINARY,    24
.equ NODE_CALL,       25
.equ NODE_INDEX,      26
.equ NODE_ARRAY_INIT, 27
.equ NODE_ARRAY_FILL, 28

# Symbol offsets (64 B)
.equ SY_KIND,       0
.equ SY_TYPE,       4
.equ SY_SCOPE,      8
.equ SY_FUNC,       12
.equ SY_SLOT,       16
.equ SY_FLAGS,      20
.equ SY_NOFF,       24
.equ SY_NLEN,       28
.equ SY_LINE,       32
.equ SY_COL,        36
.equ SY_LEN,        40
.equ SY_AST,        44
.equ SY_ARRLEN,     48

.equ SYM_VAR,          1
.equ SYM_CONST,        2
.equ SYM_PARAM,        3
.equ SYM_FUNC,         4
.equ SYM_ARRAY,        5
.equ SYM_STATIC_ARRAY, 6
.equ SYM_FLAG_CONST,   2

# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

# code_checker_run() -> eax = 0 (PASS), 1 (E003 overflow), 2 (E1xx error)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
code_checker_run:
    pushq %rbx
    pushq %r12
    subq $8, %rsp                # 16-byte aligned

    movl $0, cc_tok_pos(%rip)
    movl $0, cc_overflow(%rip)
    movl $0, cc_loop_depth(%rip)
    movl $0, cc_scope_depth(%rip)
    movl $0, cc_cur_func_sym(%rip)
    movl $0, cc_last_arrlen(%rip)
    movl $-1, cc_sarr_tail(%rip)
    movl $0, cc_cur_func_id(%rip)
    movl $0, cc_func_counter(%rip)
    movl $0, cc_main_found(%rip)
    movl err_count(%rip), %ebx   # snapshot starting error count

    # Phase 1: Lex
    call cc_lex
    cmpl $0, cc_overflow(%rip)
    jne .Lcc_sys_fail

    # Phase 2: Parse into single AST
    call cc_parse_program
    movl %eax, ast_root(%rip)
    cmpl $0, cc_overflow(%rip)
    jne .Lcc_sys_fail

    # Phase 3: Scope/name resolution + structural checks (if parser built root)
    cmpl $0, ast_root(%rip)
    jl .Lcc_check_errs
    call cc_resolve_and_check
    cmpl $0, cc_overflow(%rip)
    jne .Lcc_sys_fail

.Lcc_check_errs:
    cmpl %ebx, err_count(%rip)
    jne .Lcc_fail

    # Compute ID1 = fnv1a(BASIS, "CODE_v1", source_buf[0..source_len], ast_buf[0..ast_bytes])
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
    movq %rax, id1_val(%rip)

    movl $STAGE_PASS, stage1_status(%rip)
    xorl %eax, %eax
    jmp .Lcc_ret

.Lcc_fail:
    movl $STAGE_FAIL, stage1_status(%rip)
    movl $2, %eax
    jmp .Lcc_ret

.Lcc_sys_fail:
    movl $STAGE_FAIL, stage1_status(%rip)
    movl $1, %eax

.Lcc_ret:
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Phase 1: Lexer
# ---------------------------------------------------------------------------

# cc_emit_tok(edi=kind, esi=line, edx=col, ecx=len, r8=start, r9=intval) -> eax=0/1(ovf)
# preserves: rbx, rbp, r12-r15 | clobbers: r10, r11
cc_emit_tok:
    movl tokens_count(%rip), %eax
    cmpl $TOKENS_CAP, %eax
    jae .Lcet_ovf
    imull $TOKEN_SIZE, %eax, %r10d
    leaq tokens_buf(%rip), %r11
    addq %r10, %r11
    movl %edi, TK_KIND(%r11)
    movl %esi, TK_LINE(%r11)
    movl %edx, TK_COL(%r11)
    movl %ecx, TK_LEN(%r11)
    movq %r8,  TK_START(%r11)
    movq %r9,  TK_INTVAL(%r11)
    incl %eax
    movl %eax, tokens_count(%rip)
    xorl %eax, %eax
    ret
.Lcet_ovf:
    movl $1, cc_overflow(%rip)
    movl $3, %edi                # E003
    xorl %esi, %esi              # DIAG_SYS
    xorl %edx, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    xorq %r9, %r9
    call diag_add_error
    movl $1, %eax
    ret

# cc_lex() -> void
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
cc_lex:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                # 6 pushes + 8 + ret = 56? Wait: 48+8+8=64 (16-aligned!)

    leaq source_buf(%rip), %r12  # source base
    movq source_len(%rip), %r13  # source length
    xorq %rbx, %rbx              # offset
    movl $1, %r14d               # line
    movl $1, %r15d               # col

.Llex_loop:
    cmpq %r13, %rbx
    jae .Llex_eof
    movzbl (%r12, %rbx, 1), %eax

    # Whitespace
    cmpb $' ', %al
    je .Llex_ws
    cmpb $'\t', %al
    je .Llex_ws
    cmpb $'\r', %al
    je .Llex_ws
    cmpb $'\n', %al
    je .Llex_nl

    # Comment //
    cmpb $'/', %al
    jne .Llex_not_comment
    movq %rbx, %rcx
    incq %rcx
    cmpq %r13, %rcx
    jae .Llex_not_comment
    cmpb $'/', (%r12, %rcx, 1)
    jne .Llex_not_comment
.Llex_skip_cmt:
    cmpq %r13, %rbx
    jae .Llex_eof
    cmpb $'\n', (%r12, %rbx, 1)
    je .Llex_nl
    incq %rbx
    incl %r15d
    jmp .Llex_skip_cmt

.Llex_ws:
    incq %rbx
    incl %r15d
    jmp .Llex_loop
.Llex_nl:
    incq %rbx
    incl %r14d
    movl $1, %r15d
    jmp .Llex_loop

.Llex_not_comment:
    # Identifier / keyword: [A-Za-z_]
    movl %eax, %edi
    call is_ident_start
    testl %eax, %eax
    jnz .Llex_ident

    # Integer literal: [0-9]
    movzbl (%r12, %rbx, 1), %eax
    cmpb $'0', %al
    jb .Llex_punct
    cmpb $'9', %al
    jbe .Llex_int

.Llex_punct:
    movzbl (%r12, %rbx, 1), %eax
    movq %rbx, %r8               # start offset
    movl %r14d, %esi             # line
    movl %r15d, %edx             # col
    movl $1, %ecx                # default len 1
    xorq %r9, %r9

    # Peek next char in %r10d (0 if EOF)
    xorl %r10d, %r10d
    movq %rbx, %r11
    incq %r11
    cmpq %r13, %r11
    jae .Llex_p_switch
    movzbl (%r12, %r11, 1), %r10d

.Llex_p_switch:
    cmpb $'(', %al;  je .Lp_lparen
    cmpb $')', %al;  je .Lp_rparen
    cmpb $'{', %al;  je .Lp_lbrace
    cmpb $'}', %al;  je .Lp_rbrace
    cmpb $'[', %al;  je .Lp_lbracket
    cmpb $']', %al;  je .Lp_rbracket
    cmpb $':', %al;  je .Lp_colon
    cmpb $';', %al;  je .Lp_semi
    cmpb $',', %al;  je .Lp_comma
    cmpb $'+', %al;  je .Lp_plus
    cmpb $'-', %al;  je .Lp_minus
    cmpb $'*', %al;  je .Lp_star
    cmpb $'/', %al;  je .Lp_slash
    cmpb $'%', %al;  je .Lp_pct
    cmpb $'=', %al;  je .Lp_eq
    cmpb $'!', %al;  je .Lp_bang
    cmpb $'<', %al;  je .Lp_lt
    cmpb $'>', %al;  je .Lp_gt
    cmpb $'&', %al;  je .Lp_amp
    cmpb $'|', %al;  je .Lp_pipe
    cmpb $'^', %al;  je .Lp_caret
    cmpb $'~', %al;  je .Lp_tilde

    # Invalid char -> E101
    movl $101, %edi
    movl $DIAG_CODE, %esi
    movl %r14d, %edx
    movl %r15d, %ecx
    movl $1, %r8d
    xorq %r9, %r9
    call diag_add_error
    incq %rbx
    incl %r15d
    jmp .Llex_loop

.Lp_lparen: movl $TOK_LPAREN, %edi; jmp .Lp_emit1
.Lp_rparen: movl $TOK_RPAREN, %edi; jmp .Lp_emit1
.Lp_lbrace: movl $TOK_LBRACE, %edi; jmp .Lp_emit1
.Lp_rbrace:   movl $TOK_RBRACE,   %edi; jmp .Lp_emit1
.Lp_lbracket: movl $TOK_LBRACKET, %edi; jmp .Lp_emit1
.Lp_rbracket: movl $TOK_RBRACKET, %edi; jmp .Lp_emit1
.Lp_colon:  movl $TOK_COLON,  %edi; jmp .Lp_emit1
.Lp_semi:   movl $TOK_SEMI,   %edi; jmp .Lp_emit1
.Lp_comma:  movl $TOK_COMMA,  %edi; jmp .Lp_emit1
.Lp_plus:   movl $TOK_PLUS,   %edi; jmp .Lp_emit1
.Lp_minus:  movl $TOK_MINUS,  %edi; jmp .Lp_emit1
.Lp_star:   movl $TOK_STAR,   %edi; jmp .Lp_emit1
.Lp_slash:  movl $TOK_SLASH,   %edi; jmp .Lp_emit1
.Lp_pct:    movl $TOK_PERCENT, %edi; jmp .Lp_emit1
.Lp_caret:  movl $TOK_BIT_XOR, %edi; jmp .Lp_emit1
.Lp_tilde:  movl $TOK_BIT_NOT, %edi; jmp .Lp_emit1

.Lp_eq:
    cmpb $'=', %r10b
    jne .Lp_assign
    movl $TOK_EQ, %edi
    jmp .Lp_emit2
.Lp_assign:
    movl $TOK_ASSIGN, %edi
    jmp .Lp_emit1

.Lp_bang:
    cmpb $'=', %r10b
    jne .Lp_not
    movl $TOK_NE, %edi
    jmp .Lp_emit2
.Lp_not:
    movl $TOK_NOT, %edi
    jmp .Lp_emit1

.Lp_lt:
    cmpb $'=', %r10b
    jne .Lp_lt_shl
    movl $TOK_LE, %edi
    jmp .Lp_emit2
.Lp_lt_shl:
    cmpb $'<', %r10b
    jne .Lp_lt1
    movl $TOK_SHL, %edi
    jmp .Lp_emit2
.Lp_lt1:
    movl $TOK_LT, %edi
    jmp .Lp_emit1

.Lp_gt:
    cmpb $'=', %r10b
    jne .Lp_gt_shr
    movl $TOK_GE, %edi
    jmp .Lp_emit2
.Lp_gt_shr:
    cmpb $'>', %r10b
    jne .Lp_gt1
    movl $TOK_SHR, %edi
    jmp .Lp_emit2
.Lp_gt1:
    movl $TOK_GT, %edi
    jmp .Lp_emit1

.Lp_amp:
    cmpb $'&', %r10b
    jne .Lp_bit_and
    movl $TOK_AND, %edi
    jmp .Lp_emit2
.Lp_bit_and:
    movl $TOK_BIT_AND, %edi
    jmp .Lp_emit1

.Lp_pipe:
    cmpb $'|', %r10b
    jne .Lp_bit_or
    movl $TOK_OR, %edi
    jmp .Lp_emit2
.Lp_bit_or:
    movl $TOK_BIT_OR, %edi
    jmp .Lp_emit1

.Lp_emit2:
    movl $2, %ecx
    call cc_emit_tok
    testl %eax, %eax
    jnz .Llex_done
    addq $2, %rbx
    addl $2, %r15d
    jmp .Llex_loop

.Lp_emit1:
    movl $1, %ecx
    call cc_emit_tok
    testl %eax, %eax
    jnz .Llex_done
    incq %rbx
    incl %r15d
    jmp .Llex_loop

.Llex_ident:
    movq %rbx, %rbp              # start offset
    movl %r15d, 0(%rsp)          # start col
.Llex_id_loop:
    incq %rbx
    incl %r15d
    cmpq %r13, %rbx
    jae .Llex_id_end
    movzbl (%r12, %rbx, 1), %edi
    call is_ident_cont
    testl %eax, %eax
    jnz .Llex_id_loop
.Llex_id_end:
    movq %rbx, %rcx
    subq %rbp, %rcx              # length
    cmpl $MAX_IDENT_LEN, %ecx
    jbe .Llex_id_kw
    pushq %rcx
    movl $113, %edi              # E113: ident too long
    movl $DIAG_CODE, %esi
    movl %r14d, %edx
    movl 8(%rsp), %ecx           # start col (shifted by push)
    movl 0(%rsp), %r8d           # span len
    xorq %r9, %r9
    call diag_add_error
    popq %rcx
.Llex_id_kw:
    leaq (%r12, %rbp, 1), %rdi
    movl %ecx, %esi
    pushq %rcx
    call cc_lookup_kw
    popq %rcx
    movl %eax, %edi              # kind
    movl %r14d, %esi             # line
    movl 0(%rsp), %edx           # col
    movq %rbp, %r8               # start offset
    xorq %r9, %r9
    cmpb $TOK_TRUE, %al
    jne .Llex_id_chk_false
    movq $1, %r9
    jmp .Llex_id_emit
.Llex_id_chk_false:
    cmpb $TOK_FALSE, %al
    jne .Llex_id_emit
    xorq %r9, %r9
.Llex_id_emit:
    call cc_emit_tok
    testl %eax, %eax
    jnz .Llex_done
    jmp .Llex_loop

.Llex_int:
    movq %rbx, %rbp              # start offset
    movl %r15d, 0(%rsp)          # start col
    xorq %r9, %r9                # accumulator
    xorl %r10d, %r10d            # overflow flag
    movabsq $0x7fffffffffffffff, %r11
.Llex_int_loop:
    cmpq %r13, %rbx
    jae .Llex_int_end
    movzbl (%r12, %rbx, 1), %eax
    cmpb $'0', %al
    jb .Llex_int_end
    cmpb $'9', %al
    ja .Llex_int_end
    subl $'0', %eax
    # Overflow check: acc > (INT64_MAX - digit) / 10
    movq %r11, %rcx
    subq %rax, %rcx
    pushq %rax
    movq %rcx, %rax
    xorl %edx, %edx
    movl $10, %ecx
    divq %rcx
    cmpq %rax, %r9
    popq %rax
    jbe .Llex_int_ok
    movl $1, %r10d
    jmp .Llex_int_adv
.Llex_int_ok:
    imulq $10, %r9, %r9
    addq %rax, %r9
.Llex_int_adv:
    incq %rbx
    incl %r15d
    jmp .Llex_int_loop
.Llex_int_end:
    movq %rbx, %rcx
    subq %rbp, %rcx              # len
    testl %r10d, %r10d
    jz .Llex_int_emit
    pushq %rcx
    pushq %r9
    movl $113, %edi              # E113: integer overflow
    movl $DIAG_CODE, %esi
    movl %r14d, %edx
    movl 16(%rsp), %ecx
    movl 8(%rsp), %r8d
    xorq %r9, %r9
    call diag_add_error
    popq %r9
    popq %rcx
.Llex_int_emit:
    movl $TOK_INT, %edi
    movl %r14d, %esi
    movl 0(%rsp), %edx
    movq %rbp, %r8
    call cc_emit_tok
    testl %eax, %eax
    jnz .Llex_done
    jmp .Llex_loop

.Llex_eof:
    movl $TOK_EOF, %edi
    movl %r14d, %esi
    movl %r15d, %edx
    movl $1, %ecx
    movq %rbx, %r8
    xorq %r9, %r9
    call cc_emit_tok

.Llex_done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

is_ident_start:
    cmpb $'_', %dil
    je .Li_yes
    cmpb $'A', %dil
    jb .Li_no
    cmpb $'Z', %dil
    jbe .Li_yes
    cmpb $'a', %dil
    jb .Li_no
    cmpb $'z', %dil
    jbe .Li_yes
.Li_no:
    xorl %eax, %eax
    ret
.Li_yes:
    movl $1, %eax
    ret

is_ident_cont:
    cmpb $'0', %dil
    jb is_ident_start
    cmpb $'9', %dil
    jbe .Li_yes
    jmp is_ident_start

# cc_lookup_kw(rdi = ptr, esi = len) -> eax = TOK_*
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rdx, r8, r9
cc_lookup_kw:
    pushq %rbx
    pushq %r12
    pushq %r13
    movq %rdi, %r12
    movl %esi, %r13d
    leaq kw_table(%rip), %rbx
.Lkw_loop:
    movl 0(%rbx), %eax           # kind (0 = end)
    testl %eax, %eax
    jz .Lkw_ident
    cmpl 4(%rbx), %r13d          # len match?
    jne .Lkw_next
    movq %r12, %rdi
    movq 8(%rbx), %rsi
    movl %r13d, %edx
    call mem_eq
    testl %eax, %eax
    jnz .Lkw_found
.Lkw_next:
    addq $16, %rbx
    jmp .Lkw_loop
.Lkw_found:
    movl 0(%rbx), %eax
    popq %r13
    popq %r12
    popq %rbx
    ret
.Lkw_ident:
    movl $TOK_IDENT, %eax
    popq %r13
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Parser helpers
# ---------------------------------------------------------------------------

# cc_cur_tok() -> rax = ptr to current Token
cc_cur_tok:
    movl cc_tok_pos(%rip), %eax
    imull $TOKEN_SIZE, %eax, %eax
    leaq tokens_buf(%rip), %rcx
    addq %rcx, %rax
    ret

# cc_cur_kind() -> eax = current TOK_*
cc_cur_kind:
    call cc_cur_tok
    movl TK_KIND(%rax), %eax
    ret

# cc_advance() -> rax = ptr to consumed Token (stays on TOK_EOF)
cc_advance:
    call cc_cur_tok
    cmpl $TOK_EOF, TK_KIND(%rax)
    je .Ladv_done
    incl cc_tok_pos(%rip)
.Ladv_done:
    ret

# cc_new_node(edi=kind, esi=line, edx=col, ecx=len) -> eax = node index (or -1 on ovf)
cc_new_node:
    movl ast_count(%rip), %eax
    cmpl $AST_CAP, %eax
    jae .Lnn_ovf
    imull $AST_SIZE, %eax, %r10d
    leaq ast_buf(%rip), %r11
    addq %r10, %r11
    # Zero 64 bytes
    movq $0,  0(%r11)
    movq $0,  8(%r11)
    movq $0, 16(%r11)
    movq $0, 24(%r11)
    movq $-1, 32(%r11)           # c0 = c1 = -1
    movq $-1, 40(%r11)           # c2 = c3 = -1
    movq $-1, 48(%r11)           # next = -1, reserved = 0 (set below)
    movl $0,  52(%r11)
    movq $0,  56(%r11)

    movl %edi, AN_KIND(%r11)
    movl %esi, AN_LINE(%r11)
    movl %edx, AN_COL(%r11)
    movl %ecx, AN_LEN(%r11)
    incl ast_count(%rip)
    ret
.Lnn_ovf:
    movl $1, cc_overflow(%rip)
    movl $3, %edi
    xorl %esi, %esi
    xorl %edx, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    xorq %r9, %r9
    call diag_add_error
    movl $-1, %eax
    ret

# cc_node_ptr(edi = idx) -> rax = ASTNode*
cc_node_ptr:
    imull $AST_SIZE, %edi, %eax
    leaq ast_buf(%rip), %rcx
    addq %rcx, %rax
    ret

# cc_expect_err(edi=expected_tok, esi=err_code) -> rax=token_ptr or 0 on mismatch
cc_expect:
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    movl %edi, %ebx
    movl %esi, %r12d
    call cc_cur_tok
    cmpl %ebx, TK_KIND(%rax)
    je .Lexp_ok
    # Emit error at current token
    movl %r12d, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%rax), %edx
    movl TK_COL(%rax), %ecx
    movl TK_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    xorl %eax, %eax
    jmp .Lexp_ret
.Lexp_ok:
    pushq %rax
    call cc_advance
    popq %rax
.Lexp_ret:
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

# cc_parse_type() -> eax = TYPE_* (elem type for arrays), sets cc_last_arrlen (0=scalar, N>=1=array)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
cc_parse_type:
    movl $0, cc_last_arrlen(%rip)
    call cc_cur_tok
    movl TK_KIND(%rax), %ecx
    cmpl $TOK_I64,   %ecx; je .Lpt_i64
    cmpl $TOK_U8,    %ecx; je .Lpt_u8
    cmpl $TOK_BOOL,  %ecx; je .Lpt_bool
    cmpl $TOK_VOID,  %ecx; je .Lpt_void
    cmpl $TOK_ARRAY, %ecx; je .Lpt_array
    # Error E102
    movl $102, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%rax), %edx
    movl TK_COL(%rax), %ecx
    movl TK_LEN(%rax), %r8d
    leaq det_exp_type(%rip), %r9
    call diag_add_error
    movl $-1, %eax
    ret
.Lpt_i64:  call cc_advance; movl $TYPE_I64,  %eax; ret
.Lpt_u8:   call cc_advance; movl $TYPE_U8,   %eax; ret
.Lpt_bool: call cc_advance; movl $TYPE_BOOL, %eax; ret
.Lpt_void: call cc_advance; movl $TYPE_VOID, %eax; ret
.Lpt_array:
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    call cc_advance              # consume 'array'
    movl $TOK_LBRACKET, %edi
    movl $115, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpt_arr_fail
    # Disallow nested array[array[...], N] -> E117
    call cc_cur_tok
    cmpl $TOK_ARRAY, TK_KIND(%rax)
    jne .Lpt_arr_elem
    movl $117, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%rax), %edx
    movl TK_COL(%rax), %ecx
    movl TK_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Lpt_arr_fail
.Lpt_arr_elem:
    call cc_parse_type
    testl %eax, %eax
    js .Lpt_arr_fail
    movl %eax, %ebx              # element type
    movl $TOK_COMMA, %edi
    movl $102, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpt_arr_fail
    # Length must be positive integer literal >= 1 -> E116
    call cc_cur_tok
    movq %rax, %r12
    cmpl $TOK_INT, TK_KIND(%r12)
    jne .Lpt_arr_badlen
    cmpq $1, TK_INTVAL(%r12)
    jl .Lpt_arr_badlen
    cmpq $0x7fffffff, TK_INTVAL(%r12)
    jg .Lpt_arr_badlen
    call cc_advance              # consume INT
    movl $TOK_RBRACKET, %edi
    movl $115, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpt_arr_fail
    movq TK_INTVAL(%r12), %rax
    movl %eax, cc_last_arrlen(%rip)
    movl %ebx, %eax
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret
.Lpt_arr_badlen:
    movl $116, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%r12), %edx
    movl TK_COL(%r12), %ecx
    movl TK_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
.Lpt_arr_fail:
    movl $0, cc_last_arrlen(%rip)
    movl $-1, %eax
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

# cc_pack_name(rdi = tok_ptr) -> rax = (start_offset << 32) | len
cc_pack_name:
    movq TK_START(%rdi), %rax
    shlq $32, %rax
    movl TK_LEN(%rdi), %ecx
    orq %rcx, %rax
    ret

# cc_sync_stmt() -> skips tokens up to ';' (consumes ';') or '}' / EOF
cc_sync_stmt:
.Lsyn_loop:
    call cc_cur_kind
    cmpl $TOK_EOF, %eax
    je .Lsyn_done
    cmpl $TOK_RBRACE, %eax
    je .Lsyn_done
    cmpl $TOK_SEMI, %eax
    je .Lsyn_eat_semi
    call cc_advance
    jmp .Lsyn_loop
.Lsyn_eat_semi:
    call cc_advance
.Lsyn_done:
    ret

# ---------------------------------------------------------------------------
# Phase 2: Recursive-Descent Parser
# ---------------------------------------------------------------------------

cc_parse_program:
    pushq %rbx
    pushq %r12
    pushq %r13
    movl $NODE_PROGRAM, %edi
    movl $1, %esi
    movl $1, %edx
    movl $1, %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpp_fail
    movl %eax, %ebx              # prog_idx
    movl $-1, %r12d              # tail_func = -1

.Lpp_loop:
    cmpl $0, cc_overflow(%rip)
    jne .Lpp_fail
    call cc_cur_kind
    cmpl $TOK_EOF, %eax
    je .Lpp_done
    cmpl $TOK_FUNCTION, %eax
    je .Lpp_func
    cmpl $TOK_VAR, %eax
    je .Lpp_sarr
    cmpl $TOK_CONST, %eax
    je .Lpp_sarr
    call cc_cur_tok
    movl $102, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%rax), %edx
    movl TK_COL(%rax), %ecx
    movl TK_LEN(%rax), %r8d
    leaq det_exp_func(%rip), %r9
    call diag_add_error
    call cc_advance
    jmp .Lpp_loop

.Lpp_func:
    call cc_parse_func
    testl %eax, %eax
    js .Lpp_loop
    movl %eax, %r13d
    cmpl $-1, %r12d
    jne .Lpp_link
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C0(%rax)
    jmp .Lpp_set_tail
.Lpp_link:
    movl %r12d, %edi
    call cc_node_ptr
    movl %r13d, AN_NEXT(%rax)
.Lpp_set_tail:
    movl %r13d, %r12d
    jmp .Lpp_loop

.Lpp_sarr:
    call cc_parse_static_array
    testl %eax, %eax
    js .Lpp_loop
    movl %eax, %r13d
    cmpl $-1, cc_sarr_tail(%rip)
    jne .Lpp_sarr_link
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C1(%rax)
    jmp .Lpp_sarr_tail
.Lpp_sarr_link:
    movl cc_sarr_tail(%rip), %edi
    call cc_node_ptr
    movl %r13d, AN_NEXT(%rax)
.Lpp_sarr_tail:
    movl %r13d, cc_sarr_tail(%rip)
    jmp .Lpp_loop

.Lpp_done:
    movl %ebx, %eax
    jmp .Lpp_ret
.Lpp_fail:
    movl $-1, %eax
.Lpp_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_func:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    call cc_advance              # consume 'function'
    movl $TOK_IDENT, %edi
    movl $102, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpf_fail
    movq %rax, %r12              # name tok*

    movl $NODE_FUNC, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpf_fail
    movl %eax, %ebx              # func_node_idx
    movq %r12, %rdi
    call cc_pack_name
    movq %rax, %r13              # packed name
    movl %ebx, %edi
    call cc_node_ptr
    movq %r13, AN_VAL(%rax)

    movl $TOK_LPAREN, %edi
    movl $104, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpf_sync

    # Parameter list
    xorl %r14d, %r14d            # param_count
    movl $-1, %r15d              # tail param
    call cc_cur_kind
    cmpl $TOK_RPAREN, %eax
    je .Lpf_rparen
.Lpf_param_loop:
    movl $TOK_IDENT, %edi
    movl $102, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpf_sync
    movq %rax, %r12              # param name tok

    movl $TOK_COLON, %edi
    movl $102, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpf_sync

    call cc_parse_type
    testl %eax, %eax
    js .Lpf_sync
    cmpl $0, cc_last_arrlen(%rip)
    je .Lpf_param_type_ok
    call cc_cur_tok
    movl $117, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%rax), %edx
    movl TK_COL(%rax), %ecx
    movl TK_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    movl $0, cc_last_arrlen(%rip)
    jmp .Lpf_sync
.Lpf_param_type_ok:
    movl %eax, 0(%rsp)           # param type

    movl $NODE_PARAM, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpf_fail
    movl %eax, %ebp              # param node idx
    movq %r12, %rdi
    call cc_pack_name
    movq %rax, %r13
    movl %ebp, %edi
    call cc_node_ptr
    movl 0(%rsp), %ecx
    movl %ecx, AN_TYPE(%rax)
    movq %r13, AN_VAL(%rax)

    cmpl $-1, %r15d
    jne .Lpf_plink
    movl %ebx, %edi
    call cc_node_ptr
    movl %ebp, AN_C0(%rax)
    jmp .Lpf_ptail
.Lpf_plink:
    movl %r15d, %edi
    call cc_node_ptr
    movl %ebp, AN_NEXT(%rax)
.Lpf_ptail:
    movl %ebp, %r15d
    incl %r14d

    call cc_cur_kind
    cmpl $TOK_COMMA, %eax
    jne .Lpf_rparen
    call cc_advance
    jmp .Lpf_param_loop

.Lpf_rparen:
    movl $TOK_RPAREN, %edi
    movl $104, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpf_sync

    movl $TOK_COLON, %edi
    movl $102, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpf_sync

    call cc_parse_type
    testl %eax, %eax
    js .Lpf_sync
    cmpl $0, cc_last_arrlen(%rip)
    je .Lpf_ret_ok
    call cc_cur_tok
    movl $117, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%rax), %edx
    movl TK_COL(%rax), %ecx
    movl TK_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    movl $0, cc_last_arrlen(%rip)
    jmp .Lpf_sync
.Lpf_ret_ok:
    movl %eax, 0(%rsp)           # ret_type

    movl %ebx, %edi
    call cc_node_ptr
    movl 0(%rsp), %ecx
    movl %ecx, AN_TYPE(%rax)
    movq %r14, AN_EXTRA(%rax)    # param_count

    call cc_parse_block
    testl %eax, %eax
    js .Lpf_fail
    movl %eax, %r13d
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C1(%rax)

    movl %ebx, %eax
    jmp .Lpf_ret
.Lpf_sync:
    call cc_sync_stmt
.Lpf_fail:
    movl $-1, %eax
.Lpf_ret:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

cc_parse_block:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_cur_tok
    movq %rax, %r12
    movl $TOK_LBRACE, %edi
    movl $105, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpb_fail

    movl $NODE_BLOCK, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpb_fail
    movl %eax, %ebx              # block_idx
    movl $-1, %r12d              # tail_stmt

.Lpb_loop:
    cmpl $0, cc_overflow(%rip)
    jne .Lpb_fail
    call cc_cur_kind
    cmpl $TOK_RBRACE, %eax
    je .Lpb_close
    cmpl $TOK_EOF, %eax
    je .Lpb_eof
    call cc_parse_stmt
    testl %eax, %eax
    js .Lpb_loop
    movl %eax, %r13d
    cmpl $-1, %r12d
    jne .Lpb_link
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C0(%rax)
    jmp .Lpb_tail
.Lpb_link:
    movl %r12d, %edi
    call cc_node_ptr
    movl %r13d, AN_NEXT(%rax)
.Lpb_tail:
    movl %r13d, %r12d
    jmp .Lpb_loop

.Lpb_eof:
    call cc_cur_tok
    movl $105, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%rax), %edx
    movl TK_COL(%rax), %ecx
    movl TK_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Lpb_ok
.Lpb_close:
    call cc_advance              # consume '}'
.Lpb_ok:
    movl %ebx, %eax
    jmp .Lpb_ret
.Lpb_fail:
    movl $-1, %eax
.Lpb_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_stmt:
    call cc_cur_kind
    cmpl $TOK_VAR,      %eax; je cc_parse_vardecl
    cmpl $TOK_CONST,    %eax; je cc_parse_vardecl
    cmpl $TOK_IF,       %eax; je cc_parse_if
    cmpl $TOK_WHILE,    %eax; je cc_parse_while
    cmpl $TOK_BREAK,    %eax; je cc_parse_break
    cmpl $TOK_CONTINUE, %eax; je cc_parse_continue
    cmpl $TOK_RETURN,   %eax; je cc_parse_return
    cmpl $TOK_WRITE,    %eax; je cc_parse_write
    cmpl $TOK_IDENT,    %eax; je cc_parse_ident_stmt
    # Unexpected token inside block
    call cc_cur_tok
    movl $102, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%rax), %edx
    movl TK_COL(%rax), %ecx
    movl TK_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    call cc_sync_stmt
    movl $-1, %eax
    ret

cc_parse_vardecl:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp

    call cc_advance              # var or const
    xorl %r13d, %r13d
    cmpl $TOK_CONST, TK_KIND(%rax)
    jne .Lvd_ident
    movl $1, %r13d               # is_const = 1
.Lvd_ident:
    movl $TOK_IDENT, %edi
    movl $102, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lvd_sync
    movq %rax, %r12              # ident tok*

    movl $TOK_COLON, %edi
    movl $102, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lvd_sync

    call cc_parse_type
    testl %eax, %eax
    js .Lvd_sync
    movl %eax, 0(%rsp)           # decl type (elem type for arrays)
    movl cc_last_arrlen(%rip), %eax
    movl %eax, 4(%rsp)           # arrlen (0=scalar, N>=1=array)
    movl $0, cc_last_arrlen(%rip)

    # Require '=' (E106 if missing initial value!)
    call cc_cur_tok
    cmpl $TOK_ASSIGN, TK_KIND(%rax)
    je .Lvd_have_eq
    movl $106, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%r12), %edx
    movl TK_COL(%r12), %ecx
    movl TK_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Lvd_sync
.Lvd_have_eq:
    call cc_advance              # consume '='
    cmpl $0, 4(%rsp)
    jne .Lvd_arr_init
    call cc_parse_expr
    jmp .Lvd_init_done
.Lvd_arr_init:
    call cc_parse_array_init
.Lvd_init_done:
    testl %eax, %eax
    js .Lvd_sync
    movl %eax, %r14d             # init expr idx

    movl $TOK_SEMI, %edi
    movl $103, %esi
    call cc_expect

    movl $NODE_VAR_DECL, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lvd_fail
    movl %eax, %ebx
    movq %r12, %rdi
    call cc_pack_name
    movq %rax, %r12
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_FLAGS(%rax)
    movl 0(%rsp), %ecx
    movl %ecx, AN_TYPE(%rax)
    movq %r12, AN_VAL(%rax)
    movl %r14d, AN_C0(%rax)
    movl 4(%rsp), %ecx
    movq %rcx, AN_EXTRA(%rax)
    movl %ebx, %eax
    jmp .Lvd_ret
.Lvd_sync:
    call cc_sync_stmt
.Lvd_fail:
    movl $-1, %eax
.Lvd_ret:
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# cc_parse_static_array() -> eax = NODE_STATIC_ARRAY idx (or -1 on error)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
cc_parse_static_array:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp

    call cc_advance              # var or const
    xorl %r13d, %r13d
    cmpl $TOK_CONST, TK_KIND(%rax)
    jne .Lpsa_ident
    movl $1, %r13d
.Lpsa_ident:
    movl $TOK_IDENT, %edi
    movl $102, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpsa_sync
    movq %rax, %r12

    movl $TOK_COLON, %edi
    movl $102, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpsa_sync

    call cc_parse_type
    testl %eax, %eax
    js .Lpsa_sync
    movl %eax, 0(%rsp)           # elem type
    movl cc_last_arrlen(%rip), %eax
    movl %eax, 4(%rsp)           # arrlen
    movl $0, cc_last_arrlen(%rip)
    cmpl $0, 4(%rsp)
    jne .Lpsa_eq
    movl $102, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%r12), %edx
    movl TK_COL(%r12), %ecx
    movl TK_LEN(%r12), %r8d
    leaq det_exp_sarr(%rip), %r9
    call diag_add_error
    jmp .Lpsa_sync
.Lpsa_eq:
    call cc_cur_tok
    cmpl $TOK_ASSIGN, TK_KIND(%rax)
    je .Lpsa_have_eq
    movl $106, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%r12), %edx
    movl TK_COL(%r12), %ecx
    movl TK_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Lpsa_sync
.Lpsa_have_eq:
    call cc_advance              # consume '='
    call cc_parse_array_init
    testl %eax, %eax
    js .Lpsa_sync
    movl %eax, %r14d

    movl $TOK_SEMI, %edi
    movl $103, %esi
    call cc_expect

    movl $NODE_STATIC_ARRAY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpsa_fail
    movl %eax, %ebx
    movq %r12, %rdi
    call cc_pack_name
    movq %rax, %r12
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_FLAGS(%rax)
    movl 0(%rsp), %ecx
    movl %ecx, AN_TYPE(%rax)
    movq %r12, AN_VAL(%rax)
    movl %r14d, AN_C0(%rax)
    movl 4(%rsp), %ecx
    movq %rcx, AN_EXTRA(%rax)
    movl %ebx, %eax
    jmp .Lpsa_ret
.Lpsa_sync:
    call cc_sync_stmt
.Lpsa_fail:
    movl $-1, %eax
.Lpsa_ret:
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# cc_parse_array_init() -> eax = NODE_ARRAY_INIT or NODE_ARRAY_FILL idx (or -1 on error)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
cc_parse_array_init:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    call cc_cur_tok
    movq %rax, %r12              # '[' token
    movl $TOK_LBRACKET, %edi
    movl $115, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpai_fail

    # Empty initializer '[]' -> E118
    call cc_cur_kind
    cmpl $TOK_RBRACKET, %eax
    jne .Lpai_first
    movl $118, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%r12), %edx
    movl TK_COL(%r12), %ecx
    movl TK_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    call cc_advance
    jmp .Lpai_fail

.Lpai_first:
    call cc_parse_expr
    testl %eax, %eax
    js .Lpai_fail
    movl %eax, %r13d             # first elem idx
    movl %eax, %r14d             # tail elem idx
    movl $1, %r15d               # count = 1

    call cc_cur_kind
    cmpl $TOK_SEMI, %eax
    je .Lpai_fill

    # Element list: [e0, e1, ...]
.Lpai_list_loop:
    call cc_cur_kind
    cmpl $TOK_COMMA, %eax
    jne .Lpai_list_end
    call cc_advance              # consume ','
    call cc_parse_expr
    testl %eax, %eax
    js .Lpai_fail
    movl %eax, %ebx
    movl %r14d, %edi
    call cc_node_ptr
    movl %ebx, AN_NEXT(%rax)
    movl %ebx, %r14d
    incl %r15d
    jmp .Lpai_list_loop
.Lpai_list_end:
    movl $TOK_RBRACKET, %edi
    movl $115, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpai_fail
    movl $NODE_ARRAY_INIT, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpai_fail
    movl %eax, %ebx
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C0(%rax)
    movq %r15, AN_EXTRA(%rax)
    movl %ebx, %eax
    jmp .Lpai_ret

    # Fill initializer: [val; N]
.Lpai_fill:
    call cc_advance              # consume ';'
    call cc_cur_tok
    movq %rax, %r14              # N token
    cmpl $TOK_INT, TK_KIND(%r14)
    jne .Lpai_bad_fill
    cmpq $1, TK_INTVAL(%r14)
    jl .Lpai_bad_fill
    cmpq $0x7fffffff, TK_INTVAL(%r14)
    jg .Lpai_bad_fill
    call cc_advance
    movl $TOK_RBRACKET, %edi
    movl $115, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpai_fail
    movl $NODE_ARRAY_FILL, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpai_fail
    movl %eax, %ebx
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C0(%rax)
    movq TK_INTVAL(%r14), %rcx
    movq %rcx, AN_EXTRA(%rax)
    movl %ebx, %eax
    jmp .Lpai_ret
.Lpai_bad_fill:
    movl $116, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%r14), %edx
    movl TK_COL(%r14), %ecx
    movl TK_LEN(%r14), %r8d
    xorq %r9, %r9
    call diag_add_error
.Lpai_fail:
    movl $-1, %eax
.Lpai_ret:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_ident_stmt:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_advance              # consume IDENT
    movq %rax, %r12              # ident tok*
    call cc_cur_kind
    cmpl $TOK_ASSIGN, %eax
    je .Lis_assign
    cmpl $TOK_LBRACKET, %eax
    je .Lis_idx_assign
    cmpl $TOK_LPAREN, %eax
    je .Lis_call
    call cc_cur_tok
    movl $102, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%rax), %edx
    movl TK_COL(%rax), %ecx
    movl TK_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    call cc_sync_stmt
    movl $-1, %eax
    jmp .Lis_ret

.Lis_assign:
    call cc_advance              # consume '='
    call cc_parse_expr
    testl %eax, %eax
    js .Lis_sync
    movl %eax, %r13d
    movl $TOK_SEMI, %edi
    movl $103, %esi
    call cc_expect
    movl $NODE_ASSIGN, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lis_fail
    movl %eax, %ebx
    movq %r12, %rdi
    call cc_pack_name
    movq %rax, %r12
    movl %ebx, %edi
    call cc_node_ptr
    movq %r12, AN_VAL(%rax)
    movl %r13d, AN_C0(%rax)
    movl %ebx, %eax
    jmp .Lis_ret

.Lis_idx_assign:
    call cc_advance              # consume '['
    call cc_parse_expr
    testl %eax, %eax
    js .Lis_sync
    movl %eax, %r13d             # idx expr
    movl $TOK_RBRACKET, %edi
    movl $115, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lis_sync
    movl $TOK_ASSIGN, %edi
    movl $102, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lis_sync
    call cc_parse_expr
    testl %eax, %eax
    js .Lis_sync
    pushq %rax
    subq $8, %rsp
    movl $TOK_SEMI, %edi
    movl $103, %esi
    call cc_expect
    movl $NODE_INDEX_ASSIGN, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lis_ia_fail
    movl %eax, %ebx
    movq %r12, %rdi
    call cc_pack_name
    movq %rax, %r12
    movl %ebx, %edi
    call cc_node_ptr
    movq %r12, AN_VAL(%rax)
    movl %r13d, AN_C0(%rax)
    addq $8, %rsp
    popq %rcx
    movl %ecx, AN_C1(%rax)
    movl %ebx, %eax
    jmp .Lis_ret
.Lis_ia_fail:
    addq $16, %rsp
    jmp .Lis_fail

.Lis_call:
    movq %r12, %rdi
    call cc_parse_call_after_ident
    testl %eax, %eax
    js .Lis_sync
    movl %eax, %r13d
    movl $TOK_SEMI, %edi
    movl $103, %esi
    call cc_expect
    movl $NODE_CALL_STMT, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lis_fail
    movl %eax, %ebx
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C0(%rax)
    movl %ebx, %eax
    jmp .Lis_ret

.Lis_sync:
    call cc_sync_stmt
.Lis_fail:
    movl $-1, %eax
.Lis_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_if:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_advance              # consume 'if'
    movq %rax, %r12
    movl $TOK_LPAREN, %edi
    movl $104, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lif_sync
    call cc_parse_expr
    testl %eax, %eax
    js .Lif_sync
    movl %eax, %r13d             # cond
    movl $TOK_RPAREN, %edi
    movl $104, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lif_sync

    movl $NODE_IF, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lif_fail
    movl %eax, %ebx
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C0(%rax)

    call cc_parse_block
    testl %eax, %eax
    js .Lif_fail
    movl %eax, %r13d
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C1(%rax)

    call cc_cur_kind
    cmpl $TOK_ELSE, %eax
    jne .Lif_ok
    call cc_advance              # consume 'else'
    call cc_cur_kind
    cmpl $TOK_IF, %eax
    je .Lif_else_if
    call cc_parse_block
    jmp .Lif_else_set
.Lif_else_if:
    call cc_parse_if
.Lif_else_set:
    testl %eax, %eax
    js .Lif_fail
    movl %eax, %r13d
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C2(%rax)
.Lif_ok:
    movl %ebx, %eax
    jmp .Lif_ret
.Lif_sync:
    call cc_sync_stmt
.Lif_fail:
    movl $-1, %eax
.Lif_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_while:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_advance              # consume 'while'
    movq %rax, %r12
    movl $TOK_LPAREN, %edi
    movl $104, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lwh_sync
    call cc_parse_expr
    testl %eax, %eax
    js .Lwh_sync
    movl %eax, %r13d
    movl $TOK_RPAREN, %edi
    movl $104, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lwh_sync

    movl $NODE_WHILE, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lwh_fail
    movl %eax, %ebx
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C0(%rax)

    call cc_parse_block
    testl %eax, %eax
    js .Lwh_fail
    movl %eax, %r13d
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C1(%rax)
    movl %ebx, %eax
    jmp .Lwh_ret
.Lwh_sync:
    call cc_sync_stmt
.Lwh_fail:
    movl $-1, %eax
.Lwh_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_break:
    pushq %rbx
    call cc_advance
    movq %rax, %rbx
    movl $TOK_SEMI, %edi
    movl $103, %esi
    call cc_expect
    movl $NODE_BREAK, %edi
    movl TK_LINE(%rbx), %esi
    movl TK_COL(%rbx), %edx
    movl TK_LEN(%rbx), %ecx
    call cc_new_node
    popq %rbx
    ret

cc_parse_continue:
    pushq %rbx
    call cc_advance
    movq %rax, %rbx
    movl $TOK_SEMI, %edi
    movl $103, %esi
    call cc_expect
    movl $NODE_CONTINUE, %edi
    movl TK_LINE(%rbx), %esi
    movl TK_COL(%rbx), %edx
    movl TK_LEN(%rbx), %ecx
    call cc_new_node
    popq %rbx
    ret

cc_parse_return:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_advance
    movq %rax, %r12
    movl $-1, %r13d
    call cc_cur_kind
    cmpl $TOK_SEMI, %eax
    je .Lret_semi
    call cc_parse_expr
    testl %eax, %eax
    js .Lret_sync
    movl %eax, %r13d
.Lret_semi:
    movl $TOK_SEMI, %edi
    movl $103, %esi
    call cc_expect
    movl $NODE_RETURN, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lret_fail
    movl %eax, %ebx
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C0(%rax)
    movl %ebx, %eax
    jmp .Lret_done
.Lret_sync:
    call cc_sync_stmt
.Lret_fail:
    movl $-1, %eax
.Lret_done:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_write:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_advance
    movq %rax, %r12
    movl $TOK_LPAREN, %edi
    movl $104, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lwr_sync
    call cc_parse_expr
    testl %eax, %eax
    js .Lwr_sync
    movl %eax, %r13d
    movl $TOK_RPAREN, %edi
    movl $104, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lwr_sync
    movl $TOK_SEMI, %edi
    movl $103, %esi
    call cc_expect
    movl $NODE_WRITE, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lwr_fail
    movl %eax, %ebx
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C0(%rax)
    movl %ebx, %eax
    jmp .Lwr_done
.Lwr_sync:
    call cc_sync_stmt
.Lwr_fail:
    movl $-1, %eax
.Lwr_done:
    popq %r13
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Expressions (full precedence: || < && < == != < < <= > >= < + - < * / % < unary < primary)
# ---------------------------------------------------------------------------

cc_parse_expr:
    jmp cc_parse_or

cc_parse_or:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_parse_and
    testl %eax, %eax
    js .Lpo_ret
    movl %eax, %ebx
.Lpo_loop:
    call cc_cur_kind
    cmpl $TOK_OR, %eax
    jne .Lpo_ok
    call cc_advance
    movq %rax, %r12
    call cc_parse_and
    testl %eax, %eax
    js .Lpo_ret
    movl %eax, %r13d
    movl $NODE_BINARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpo_ret
    movl %eax, %edi
    pushq %rax
    call cc_node_ptr
    movl $TOK_OR, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    movl %r13d, AN_C1(%rax)
    popq %rbx
    jmp .Lpo_loop
.Lpo_ok:
    movl %ebx, %eax
.Lpo_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_and:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_parse_bitor
    testl %eax, %eax
    js .Lpa_ret
    movl %eax, %ebx
.Lpa_loop:
    call cc_cur_kind
    cmpl $TOK_AND, %eax
    jne .Lpa_ok
    call cc_advance
    movq %rax, %r12
    call cc_parse_bitor
    testl %eax, %eax
    js .Lpa_ret
    movl %eax, %r13d
    movl $NODE_BINARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpa_ret
    movl %eax, %edi
    pushq %rax
    call cc_node_ptr
    movl $TOK_AND, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    movl %r13d, AN_C1(%rax)
    popq %rbx
    jmp .Lpa_loop
.Lpa_ok:
    movl %ebx, %eax
.Lpa_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

# Bitwise OR parser (precedence: && < | < ^)
# In: none | Out: %eax = node idx or -1 on error
cc_parse_bitor:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_parse_bitxor
    testl %eax, %eax
    js .Lpbo_ret
    movl %eax, %ebx
.Lpbo_loop:
    call cc_cur_kind
    cmpl $TOK_BIT_OR, %eax
    jne .Lpbo_ok
    call cc_advance
    movq %rax, %r12
    call cc_parse_bitxor
    testl %eax, %eax
    js .Lpbo_ret
    movl %eax, %r13d
    movl $NODE_BINARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpbo_ret
    movl %eax, %edi
    pushq %rax
    call cc_node_ptr
    movl $TOK_BIT_OR, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    movl %r13d, AN_C1(%rax)
    popq %rbx
    jmp .Lpbo_loop
.Lpbo_ok:
    movl %ebx, %eax
.Lpbo_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

# Bitwise XOR parser (precedence: | < ^ < &)
# In: none | Out: %eax = node idx or -1 on error
cc_parse_bitxor:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_parse_bitand
    testl %eax, %eax
    js .Lpbx_ret
    movl %eax, %ebx
.Lpbx_loop:
    call cc_cur_kind
    cmpl $TOK_BIT_XOR, %eax
    jne .Lpbx_ok
    call cc_advance
    movq %rax, %r12
    call cc_parse_bitand
    testl %eax, %eax
    js .Lpbx_ret
    movl %eax, %r13d
    movl $NODE_BINARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpbx_ret
    movl %eax, %edi
    pushq %rax
    call cc_node_ptr
    movl $TOK_BIT_XOR, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    movl %r13d, AN_C1(%rax)
    popq %rbx
    jmp .Lpbx_loop
.Lpbx_ok:
    movl %ebx, %eax
.Lpbx_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

# Bitwise AND parser (precedence: ^ < & < == !=)
# In: none | Out: %eax = node idx or -1 on error
cc_parse_bitand:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_parse_eq
    testl %eax, %eax
    js .Lpba_ret
    movl %eax, %ebx
.Lpba_loop:
    call cc_cur_kind
    cmpl $TOK_BIT_AND, %eax
    jne .Lpba_ok
    call cc_advance
    movq %rax, %r12
    call cc_parse_eq
    testl %eax, %eax
    js .Lpba_ret
    movl %eax, %r13d
    movl $NODE_BINARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpba_ret
    movl %eax, %edi
    pushq %rax
    call cc_node_ptr
    movl $TOK_BIT_AND, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    movl %r13d, AN_C1(%rax)
    popq %rbx
    jmp .Lpba_loop
.Lpba_ok:
    movl %ebx, %eax
.Lpba_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_eq:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_parse_cmp
    testl %eax, %eax
    js .Lpe_ret
    movl %eax, %ebx
.Lpe_loop:
    call cc_cur_kind
    cmpl $TOK_EQ, %eax
    je .Lpe_take
    cmpl $TOK_NE, %eax
    je .Lpe_take
    jmp .Lpe_ok
.Lpe_take:
    call cc_advance
    movq %rax, %r12
    call cc_parse_cmp
    testl %eax, %eax
    js .Lpe_ret
    movl %eax, %r13d
    movl $NODE_BINARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpe_ret
    movl %eax, %edi
    pushq %rax
    call cc_node_ptr
    movl TK_KIND(%r12), %ecx
    movl %ecx, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    movl %r13d, AN_C1(%rax)
    popq %rbx
    jmp .Lpe_loop
.Lpe_ok:
    movl %ebx, %eax
.Lpe_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_cmp:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_parse_shift
    testl %eax, %eax
    js .Lpc_ret
    movl %eax, %ebx
.Lpc_loop:
    call cc_cur_kind
    cmpl $TOK_LT, %eax; je .Lpc_take
    cmpl $TOK_LE, %eax; je .Lpc_take
    cmpl $TOK_GT, %eax; je .Lpc_take
    cmpl $TOK_GE, %eax; je .Lpc_take
    jmp .Lpc_ok
.Lpc_take:
    call cc_advance
    movq %rax, %r12
    call cc_parse_shift
    testl %eax, %eax
    js .Lpc_ret
    movl %eax, %r13d
    movl $NODE_BINARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpc_ret
    movl %eax, %edi
    pushq %rax
    call cc_node_ptr
    movl TK_KIND(%r12), %ecx
    movl %ecx, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    movl %r13d, AN_C1(%rax)
    popq %rbx
    jmp .Lpc_loop
.Lpc_ok:
    movl %ebx, %eax
.Lpc_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

# Shift parser (precedence: < <= > >= < << >> < + -)
# In: none | Out: %eax = node idx or -1 on error
cc_parse_shift:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_parse_add
    testl %eax, %eax
    js .Lpsh_ret
    movl %eax, %ebx
.Lpsh_loop:
    call cc_cur_kind
    cmpl $TOK_SHL, %eax; je .Lpsh_take
    cmpl $TOK_SHR, %eax; je .Lpsh_take
    jmp .Lpsh_ok
.Lpsh_take:
    call cc_advance
    movq %rax, %r12
    call cc_parse_add
    testl %eax, %eax
    js .Lpsh_ret
    movl %eax, %r13d
    movl $NODE_BINARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpsh_ret
    movl %eax, %edi
    pushq %rax
    call cc_node_ptr
    movl TK_KIND(%r12), %ecx
    movl %ecx, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    movl %r13d, AN_C1(%rax)
    popq %rbx
    jmp .Lpsh_loop
.Lpsh_ok:
    movl %ebx, %eax
.Lpsh_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_add:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_parse_mul
    testl %eax, %eax
    js .Lpadd_ret
    movl %eax, %ebx
.Lpadd_loop:
    call cc_cur_kind
    cmpl $TOK_PLUS, %eax;  je .Lpadd_take
    cmpl $TOK_MINUS, %eax; je .Lpadd_take
    jmp .Lpadd_ok
.Lpadd_take:
    call cc_advance
    movq %rax, %r12
    call cc_parse_mul
    testl %eax, %eax
    js .Lpadd_ret
    movl %eax, %r13d
    movl $NODE_BINARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpadd_ret
    movl %eax, %edi
    pushq %rax
    call cc_node_ptr
    movl TK_KIND(%r12), %ecx
    movl %ecx, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    movl %r13d, AN_C1(%rax)
    popq %rbx
    jmp .Lpadd_loop
.Lpadd_ok:
    movl %ebx, %eax
.Lpadd_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_mul:
    pushq %rbx
    pushq %r12
    pushq %r13
    call cc_parse_unary
    testl %eax, %eax
    js .Lpm_ret
    movl %eax, %ebx
.Lpm_loop:
    call cc_cur_kind
    cmpl $TOK_STAR, %eax;    je .Lpm_take
    cmpl $TOK_SLASH, %eax;   je .Lpm_take
    cmpl $TOK_PERCENT, %eax; je .Lpm_take
    jmp .Lpm_ok
.Lpm_take:
    call cc_advance
    movq %rax, %r12
    call cc_parse_unary
    testl %eax, %eax
    js .Lpm_ret
    movl %eax, %r13d
    movl $NODE_BINARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpm_ret
    movl %eax, %edi
    pushq %rax
    call cc_node_ptr
    movl TK_KIND(%r12), %ecx
    movl %ecx, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    movl %r13d, AN_C1(%rax)
    popq %rbx
    jmp .Lpm_loop
.Lpm_ok:
    movl %ebx, %eax
.Lpm_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_parse_unary:
    call cc_cur_kind
    cmpl $TOK_MINUS, %eax;   je .Lpu_take
    cmpl $TOK_NOT, %eax;     je .Lpu_take
    cmpl $TOK_BIT_NOT, %eax; je .Lpu_take
    jmp cc_parse_primary
.Lpu_take:
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    call cc_advance
    movq %rax, %r12
    call cc_parse_unary
    testl %eax, %eax
    js .Lpu_ret
    movl %eax, %ebx
    movl $NODE_UNARY, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpu_ret
    pushq %rax
    movl %eax, %edi
    call cc_node_ptr
    movl TK_KIND(%r12), %ecx
    movl %ecx, AN_FLAGS(%rax)
    movl %ebx, AN_C0(%rax)
    popq %rax
.Lpu_ret:
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

cc_parse_primary:
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    call cc_cur_tok
    movq %rax, %r12
    movl TK_KIND(%rax), %ecx

    cmpl $TOK_INT, %ecx
    je .Lpr_int
    cmpl $TOK_TRUE, %ecx
    je .Lpr_bool
    cmpl $TOK_FALSE, %ecx
    je .Lpr_bool
    cmpl $TOK_IDENT, %ecx
    je .Lpr_ident
    cmpl $TOK_LPAREN, %ecx
    je .Lpr_group

    movl $102, %edi
    movl $DIAG_CODE, %esi
    movl TK_LINE(%r12), %edx
    movl TK_COL(%r12), %ecx
    movl TK_LEN(%r12), %r8d
    leaq det_exp_expr(%rip), %r9
    call diag_add_error
    movl $-1, %eax
    jmp .Lpr_ret

.Lpr_int:
    call cc_advance
    movl $NODE_INT, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpr_ret
    movl %eax, %ebx
    movl %ebx, %edi
    call cc_node_ptr
    movq TK_INTVAL(%r12), %rcx
    movq %rcx, AN_VAL(%rax)
    movl %ebx, %eax
    jmp .Lpr_ret

.Lpr_bool:
    call cc_advance
    movl $NODE_BOOL, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpr_ret
    movl %eax, %ebx
    movl %ebx, %edi
    call cc_node_ptr
    movq TK_INTVAL(%r12), %rcx
    movq %rcx, AN_VAL(%rax)
    movl %ebx, %eax
    jmp .Lpr_ret

.Lpr_ident:
    call cc_advance
    call cc_cur_kind
    cmpl $TOK_LBRACKET, %eax
    je .Lpr_index
    cmpl $TOK_LPAREN, %eax
    jne .Lpr_plain_ident
    movq %r12, %rdi
    call cc_parse_call_after_ident
    jmp .Lpr_ret
.Lpr_index:
    call cc_advance              # consume '['
    call cc_parse_expr
    testl %eax, %eax
    js .Lpr_ret
    pushq %rax
    subq $8, %rsp
    movl $TOK_RBRACKET, %edi
    movl $115, %esi
    call cc_expect
    testq %rax, %rax
    jz .Lpr_idx_fail
    movl $NODE_INDEX, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpr_idx_fail
    movl %eax, %ebx
    movq %r12, %rdi
    call cc_pack_name
    movq %rax, %r12
    movl %ebx, %edi
    call cc_node_ptr
    movq %r12, AN_VAL(%rax)
    addq $8, %rsp
    popq %rcx
    movl %ecx, AN_C0(%rax)
    movl %ebx, %eax
    jmp .Lpr_ret
.Lpr_idx_fail:
    addq $16, %rsp
    movl $-1, %eax
    jmp .Lpr_ret

.Lpr_plain_ident:
    movl $NODE_IDENT, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpr_ret
    movl %eax, %ebx
    movq %r12, %rdi
    call cc_pack_name
    movq %rax, %r12
    movl %ebx, %edi
    call cc_node_ptr
    movq %r12, AN_VAL(%rax)
    movl %ebx, %eax
    jmp .Lpr_ret

.Lpr_group:
    call cc_advance              # consume '('
    call cc_parse_expr
    testl %eax, %eax
    js .Lpr_ret
    movl %eax, %ebx
    movl $TOK_RPAREN, %edi
    movl $104, %esi
    call cc_expect
    movl %ebx, %eax

.Lpr_ret:
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

# cc_parse_call_after_ident(rdi = ident_tok_ptr) -> eax = NODE_CALL idx or -1
cc_parse_call_after_ident:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdi, %r12
    call cc_advance              # consume '('

    movl $NODE_CALL, %edi
    movl TK_LINE(%r12), %esi
    movl TK_COL(%r12), %edx
    movl TK_LEN(%r12), %ecx
    call cc_new_node
    testl %eax, %eax
    js .Lpcall_fail
    movl %eax, %ebx              # call node
    movq %r12, %rdi
    call cc_pack_name
    movq %rax, %r13
    movl %ebx, %edi
    call cc_node_ptr
    movq %r13, AN_VAL(%rax)

    xorl %r14d, %r14d            # arg_count
    movl $-1, %r15d              # tail arg
    call cc_cur_kind
    cmpl $TOK_RPAREN, %eax
    je .Lpcall_close
.Lpcall_arg_loop:
    call cc_parse_expr
    testl %eax, %eax
    js .Lpcall_fail
    movl %eax, %r13d
    cmpl $-1, %r15d
    jne .Lpcall_link
    movl %ebx, %edi
    call cc_node_ptr
    movl %r13d, AN_C0(%rax)
    jmp .Lpcall_tail
.Lpcall_link:
    movl %r15d, %edi
    call cc_node_ptr
    movl %r13d, AN_NEXT(%rax)
.Lpcall_tail:
    movl %r13d, %r15d
    incl %r14d
    call cc_cur_kind
    cmpl $TOK_COMMA, %eax
    jne .Lpcall_close
    call cc_advance
    jmp .Lpcall_arg_loop
.Lpcall_close:
    movl $TOK_RPAREN, %edi
    movl $104, %esi
    call cc_expect
    movl %ebx, %edi
    call cc_node_ptr
    movq %r14, AN_EXTRA(%rax)
    movl %ebx, %eax
    jmp .Lpcall_ret
.Lpcall_fail:
    movl $-1, %eax
.Lpcall_ret:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Phase 3: Scope / Name Resolution & Structural Checks
# ---------------------------------------------------------------------------

# cc_sym_add(edi=kind, esi=type, edx=scope, ecx=func_id, r8=node_ptr) -> eax=sym_idx (-1 on ovf)
cc_sym_add:
    movl sym_count(%rip), %eax
    cmpl $SYM_CAP, %eax
    jae .Lsa_ovf
    imull $SYM_SIZE, %eax, %r10d
    leaq sym_buf(%rip), %r11
    addq %r10, %r11
    movl %edi, SY_KIND(%r11)
    movl %esi, SY_TYPE(%r11)
    movl %edx, SY_SCOPE(%r11)
    movl %ecx, SY_FUNC(%r11)
    movl $0,   SY_SLOT(%r11)
    movl $0,   SY_FLAGS(%r11)
    movq AN_VAL(%r8), %r9        # packed (off << 32) | len
    movl %r9d, SY_NLEN(%r11)
    shrq $32, %r9
    movl %r9d, SY_NOFF(%r11)
    movl AN_LINE(%r8), %r9d
    movl %r9d, SY_LINE(%r11)
    movl AN_COL(%r8), %r9d
    movl %r9d, SY_COL(%r11)
    movl AN_LEN(%r8), %r9d
    movl %r9d, SY_LEN(%r11)
    incl sym_count(%rip)
    ret
.Lsa_ovf:
    movl $1, cc_overflow(%rip)
    movl $3, %edi
    xorl %esi, %esi
    xorl %edx, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    xorq %r9, %r9
    call diag_add_error
    movl $-1, %eax
    ret

# cc_sym_find_func(edi=name_off, esi=name_len) -> eax = sym_idx or -1
cc_sym_find_func:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp
    movl %edi, %r12d
    movl %esi, %r13d
    xorl %ebx, %ebx
    movl sym_count(%rip), %r14d
.Lsff_loop:
    cmpl %r14d, %ebx
    jae .Lsff_none
    imull $SYM_SIZE, %ebx, %eax
    leaq sym_buf(%rip), %rcx
    addq %rax, %rcx
    cmpl $SYM_FUNC, SY_KIND(%rcx)
    jne .Lsff_next
    cmpl %r13d, SY_NLEN(%rcx)
    jne .Lsff_next
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq source_buf(%rip), %rsi
    movl SY_NOFF(%rcx), %eax
    addq %rax, %rsi
    movl %r13d, %edx
    call mem_eq
    testl %eax, %eax
    jnz .Lsff_found
.Lsff_next:
    incl %ebx
    jmp .Lsff_loop
.Lsff_found:
    movl %ebx, %eax
    jmp .Lsff_ret
.Lsff_none:
    movl $-1, %eax
.Lsff_ret:
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# cc_find_builtin(edi = name_off, esi = name_len) -> eax = -100/-101/-102 or 0
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
cc_find_builtin:
    pushq %r12
    pushq %r13
    subq $8, %rsp
    movl %edi, %r12d
    movl %esi, %r13d
    cmpl $9, %r13d
    jne .Lfb_chk_len
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq bi_arg_count(%rip), %rsi
    movl $9, %edx
    call mem_eq
    testl %eax, %eax
    jz .Lfb_chk_fr
    movl $-100, %eax
    jmp .Lfb_ret
.Lfb_chk_len:
    cmpl $7, %r13d
    jne .Lfb_chk_byte
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq bi_arg_len(%rip), %rsi
    movl $7, %edx
    call mem_eq
    testl %eax, %eax
    jz .Lfb_none
    movl $-101, %eax
    jmp .Lfb_ret
.Lfb_chk_byte:
    cmpl $8, %r13d
    jne .Lfb_chk_for
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq bi_arg_byte(%rip), %rsi
    movl $8, %edx
    call mem_eq
    testl %eax, %eax
    jz .Lfb_none
    movl $-102, %eax
    jmp .Lfb_ret
.Lfb_chk_for:
    cmpl $14, %r13d
    jne .Lfb_chk_fow
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq bi_file_open_r(%rip), %rsi
    movl $14, %edx
    call mem_eq
    testl %eax, %eax
    jz .Lfb_none
    movl $-103, %eax
    jmp .Lfb_ret
.Lfb_chk_fow:
    cmpl $15, %r13d
    jne .Lfb_chk_fr
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq bi_file_open_w(%rip), %rsi
    movl $15, %edx
    call mem_eq
    testl %eax, %eax
    jz .Lfb_none
    movl $-104, %eax
    jmp .Lfb_ret
.Lfb_chk_fr:
    cmpl $9, %r13d
    jne .Lfb_chk_fw_fc
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq bi_file_read(%rip), %rsi
    movl $9, %edx
    call mem_eq
    testl %eax, %eax
    jz .Lfb_none
    movl $-105, %eax
    jmp .Lfb_ret
.Lfb_chk_fw_fc:
    cmpl $10, %r13d
    jne .Lfb_none
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq bi_file_write(%rip), %rsi
    movl $10, %edx
    call mem_eq
    testl %eax, %eax
    jz .Lfb_chk_fc
    movl $-106, %eax
    jmp .Lfb_ret
.Lfb_chk_fc:
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq bi_file_close(%rip), %rsi
    movl $10, %edx
    call mem_eq
    testl %eax, %eax
    jz .Lfb_chk_wb
    movl $-107, %eax
    jmp .Lfb_ret
.Lfb_chk_wb:
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq bi_write_byte(%rip), %rsi
    movl $10, %edx
    call mem_eq
    testl %eax, %eax
    jz .Lfb_none
    movl $-108, %eax
    jmp .Lfb_ret
.Lfb_none:
    xorl %eax, %eax
.Lfb_ret:
    addq $8, %rsp
    popq %r13
    popq %r12
    ret

.section .rodata
bi_arg_count:  .asciz "arg_count"
bi_arg_len:    .asciz "arg_len"
bi_arg_byte:   .asciz "arg_byte"
bi_file_open_r:.asciz "file_open_read"
bi_file_open_w:.asciz "file_open_write"
bi_file_read:  .asciz "file_read"
bi_file_write: .asciz "file_write"
bi_file_close: .asciz "file_close"
bi_write_byte: .asciz "write_byte"
.section .text

# cc_sym_find_sarr(edi=name_off, esi=name_len) -> eax = sym_idx or -1
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
cc_sym_find_sarr:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp
    movl %edi, %r12d
    movl %esi, %r13d
    xorl %ebx, %ebx
    movl sym_count(%rip), %r14d
.Lsfs_loop:
    cmpl %r14d, %ebx
    jae .Lsfs_none
    imull $SYM_SIZE, %ebx, %eax
    leaq sym_buf(%rip), %rcx
    addq %rax, %rcx
    cmpl $SYM_STATIC_ARRAY, SY_KIND(%rcx)
    jne .Lsfs_next
    cmpl %r13d, SY_NLEN(%rcx)
    jne .Lsfs_next
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq source_buf(%rip), %rsi
    movl SY_NOFF(%rcx), %eax
    addq %rax, %rsi
    movl %r13d, %edx
    call mem_eq
    testl %eax, %eax
    jnz .Lsfs_found
.Lsfs_next:
    incl %ebx
    jmp .Lsfs_loop
.Lsfs_found:
    movl %ebx, %eax
    jmp .Lsfs_ret
.Lsfs_none:
    movl $-1, %eax
.Lsfs_ret:
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# cc_sym_find_var(edi=name_off, esi=name_len, edx=min_scope) -> eax = sym_idx or -1
# Searches backwards from sym_count-1 down to 0 so inner scopes shadow outer cleanly.
cc_sym_find_var:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp
    movl %edi, %r12d
    movl %esi, %r13d
    movl %edx, %r14d             # min_scope (0=any var in cur func, scope_depth=exact dup check)
    movl sym_count(%rip), %ebx
    decl %ebx
.Lsfv_loop:
    testl %ebx, %ebx
    js .Lsfv_none
    imull $SYM_SIZE, %ebx, %eax
    leaq sym_buf(%rip), %rcx
    addq %rax, %rcx
    cmpl $SYM_FUNC, SY_KIND(%rcx)
    je .Lsfv_next
    movl cc_cur_func_id(%rip), %eax
    cmpl %eax, SY_FUNC(%rcx)
    jne .Lsfv_next
    cmpl %r14d, SY_SCOPE(%rcx)
    jb .Lsfv_next
    cmpl $0, SY_SCOPE(%rcx)
    je .Lsfv_next                # popped/dead symbol (scope zeroed on pop)
    cmpl %r13d, SY_NLEN(%rcx)
    jne .Lsfv_next
    leaq source_buf(%rip), %rdi
    movl %r12d, %eax
    addq %rax, %rdi
    leaq source_buf(%rip), %rsi
    movl SY_NOFF(%rcx), %eax
    addq %rax, %rsi
    movl %r13d, %edx
    call mem_eq
    testl %eax, %eax
    jnz .Lsfv_found
.Lsfv_next:
    decl %ebx
    jmp .Lsfv_loop
.Lsfv_found:
    movl %ebx, %eax
    jmp .Lsfv_ret
.Lsfv_none:
    movl $-1, %eax
.Lsfv_ret:
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# cc_pop_scope(edi = depth) -> marks symbols at depth as dead (SY_SCOPE = 0)
cc_pop_scope:
    movl sym_count(%rip), %ecx
    xorl %eax, %eax
.Lps_loop:
    cmpl %ecx, %eax
    jae .Lps_done
    imull $SYM_SIZE, %eax, %r8d
    leaq sym_buf(%rip), %r9
    addq %r8, %r9
    cmpl $SYM_FUNC, SY_KIND(%r9)
    je .Lps_next
    cmpl %edi, SY_SCOPE(%r9)
    jne .Lps_next
    movl $0, SY_SCOPE(%r9)
.Lps_next:
    incl %eax
    jmp .Lps_loop
.Lps_done:
    ret

cc_resolve_and_check:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp

    # Pass A0: register all top-level static arrays (visible in all functions)
    movl ast_root(%rip), %edi
    call cc_node_ptr
    movl AN_C1(%rax), %ebx
    xorl %r12d, %r12d
.Lrc_pass_sarr:
    cmpl $-1, %ebx
    je .Lrc_pass_a_start
    movl %ebx, %edi
    call cc_node_ptr
    movq %rax, %r13
    movq AN_VAL(%r13), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    call cc_sym_find_sarr
    testl %eax, %eax
    js .Lrc_sarr_ok
    movl $108, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r13), %edx
    movl AN_COL(%r13), %ecx
    movl AN_LEN(%r13), %r8d
    xorq %r9, %r9
    call diag_add_error
    movq $-1, AN_VAL(%r13)
    jmp .Lrc_sarr_next
.Lrc_sarr_ok:
    movl AN_C0(%r13), %edi
    call cc_resolve_expr
    movl $SYM_STATIC_ARRAY, %edi
    movl AN_TYPE(%r13), %esi
    xorl %edx, %edx
    movl %r12d, %ecx
    movq %r13, %r8
    call cc_sym_add
    testl %eax, %eax
    js .Lrc_done
    movl %eax, %r14d
    imull $SYM_SIZE, %eax, %eax
    leaq sym_buf(%rip), %rcx
    addq %rax, %rcx
    movl %r12d, SY_SLOT(%rcx)
    movl %ebx, SY_AST(%rcx)
    movl AN_EXTRA(%r13), %edx
    movl %edx, SY_ARRLEN(%rcx)
    cmpl $0, AN_FLAGS(%r13)
    je .Lrc_sarr_store
    orl $SYM_FLAG_CONST, SY_FLAGS(%rcx)
.Lrc_sarr_store:
    movq %r14, AN_VAL(%r13)
    incl %r12d
.Lrc_sarr_next:
    movl AN_NEXT(%r13), %ebx
    jmp .Lrc_pass_sarr

.Lrc_pass_a_start:
    # Pass A: register all top-level functions (enables forward calls!)
    movl ast_root(%rip), %edi
    call cc_node_ptr
    movl AN_C0(%rax), %ebx       # first NODE_FUNC
    xorl %r12d, %r12d            # func_id counter
.Lrc_pass_a:
    cmpl $-1, %ebx
    je .Lrc_check_main
    movl %ebx, %edi
    call cc_node_ptr
    movq %rax, %r13              # NODE_FUNC*

    movq AN_VAL(%r13), %rcx
    movl %ecx, %esi              # name_len
    shrq $32, %rcx
    movl %ecx, %edi              # name_off
    call cc_sym_find_func
    testl %eax, %eax
    js .Lrc_fn_unique
    # Duplicate function E108
    movl $108, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r13), %edx
    movl AN_COL(%r13), %ecx
    movl AN_LEN(%r13), %r8d
    xorq %r9, %r9
    call diag_add_error
    movq $-1, AN_VAL(%r13)
    jmp .Lrc_fn_next

.Lrc_fn_unique:
    # Check max 6 params -> E112
    movq AN_EXTRA(%r13), %rax
    cmpl $MAX_PARAMS, %eax
    jbe .Lrc_fn_chk_main
    movl $112, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r13), %edx
    movl AN_COL(%r13), %ecx
    movl AN_LEN(%r13), %r8d
    xorq %r9, %r9
    call diag_add_error

.Lrc_fn_chk_main:
    # Check if name == "main"
    movq AN_VAL(%r13), %rcx
    movl %ecx, %edx              # name_len
    shrq $32, %rcx               # name_off
    cmpl $4, %edx
    jne .Lrc_fn_add
    leaq source_buf(%rip), %rdi
    addq %rcx, %rdi
    leaq str_main(%rip), %rsi
    movl $4, %edx
    call mem_eq
    testl %eax, %eax
    jz .Lrc_fn_add
    movl $1, cc_main_found(%rip)
    movl %r12d, main_func_id(%rip)
    # Must have 0 params and return TYPE_I64 -> else E114
    cmpl $0, AN_EXTRA(%r13)
    jne .Lrc_bad_main
    cmpl $TYPE_I64, AN_TYPE(%r13)
    jne .Lrc_bad_main
    jmp .Lrc_fn_add
.Lrc_bad_main:
    movl $114, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r13), %edx
    movl AN_COL(%r13), %ecx
    movl AN_LEN(%r13), %r8d
    xorq %r9, %r9
    call diag_add_error

.Lrc_fn_add:
    movl $SYM_FUNC, %edi
    movl AN_TYPE(%r13), %esi
    xorl %edx, %edx              # global scope 0
    movl %r12d, %ecx             # func_id
    movq %r13, %r8               # NODE_FUNC*
    call cc_sym_add
    testl %eax, %eax
    js .Lrc_done
    movl %eax, %r14d             # sym_idx
    # Record param_count in sym.slot_id & ast_idx
    imull $SYM_SIZE, %eax, %eax
    leaq sym_buf(%rip), %rcx
    addq %rax, %rcx
    movl AN_EXTRA(%r13), %edx
    movl %edx, SY_SLOT(%rcx)
    movl %ebx, SY_AST(%rcx)
    # Store sym_idx in NODE_FUNC.val_or_sym and func_id in extra high 32 bits
    movq %r14, AN_VAL(%r13)
    movl %r12d, %eax
    shlq $32, %rax
    movl AN_EXTRA(%r13), %edx
    orq %rdx, %rax
    movq %rax, AN_EXTRA(%r13)
    incl %r12d

.Lrc_fn_next:
    movl AN_NEXT(%r13), %ebx
    jmp .Lrc_pass_a

.Lrc_check_main:
    cmpl $0, cc_main_found(%rip)
    jne .Lrc_pass_b
    movl $107, %edi              # E107: missing function main(): i64
    movl $DIAG_CODE, %esi
    movl $1, %edx
    movl $1, %ecx
    movl $1, %r8d
    xorq %r9, %r9
    call diag_add_error

.Lrc_pass_b:
    movl ast_root(%rip), %edi
    call cc_node_ptr
    movl AN_C0(%rax), %ebx
.Lrc_fn_body:
    cmpl $-1, %ebx
    je .Lrc_done
    movl %ebx, %edi
    call cc_node_ptr
    movq %rax, %r13
    movl AN_VAL(%r13), %eax
    testl %eax, %eax
    js .Lrc_fn_body_next
    movl %eax, cc_cur_func_sym(%rip)
    movq AN_EXTRA(%r13), %rax
    shrq $32, %rax
    movl %eax, cc_cur_func_id(%rip)
    movl $1, cc_scope_depth(%rip)
    movl $0, cc_loop_depth(%rip)

    # Register params at scope_depth = 1
    movl AN_C0(%r13), %r12d      # first NODE_PARAM
.Lrc_param_loop:
    cmpl $-1, %r12d
    je .Lrc_walk_body
    movl %r12d, %edi
    call cc_node_ptr
    movq %rax, %r14
    movq AN_VAL(%r14), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    movl $1, %edx                # dup check at scope 1
    call cc_sym_find_var
    testl %eax, %eax
    js .Lrc_param_add
    movl $108, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r14), %edx
    movl AN_COL(%r14), %ecx
    movl AN_LEN(%r14), %r8d
    xorq %r9, %r9
    call diag_add_error
    movq $-1, AN_VAL(%r14)
    jmp .Lrc_param_next
.Lrc_param_add:
    movl $SYM_PARAM, %edi
    movl AN_TYPE(%r14), %esi
    movl $1, %edx
    movl cc_cur_func_id(%rip), %ecx
    movq %r14, %r8
    call cc_sym_add
    movq %rax, AN_VAL(%r14)
.Lrc_param_next:
    movl AN_NEXT(%r14), %r12d
    jmp .Lrc_param_loop

.Lrc_walk_body:
    movl AN_C1(%r13), %edi       # body NODE_BLOCK
    cmpl $-1, %edi
    je .Lrc_fn_body_next
    call cc_resolve_block

    # Return-path check for non-void functions (E111)
    cmpl $TYPE_VOID, AN_TYPE(%r13)
    je .Lrc_fn_pop
    movl AN_C1(%r13), %edi
    call cc_stmt_returns
    testl %eax, %eax
    jnz .Lrc_fn_pop
    movl $111, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r13), %edx
    movl AN_COL(%r13), %ecx
    movl AN_LEN(%r13), %r8d
    xorq %r9, %r9
    call diag_add_error

.Lrc_fn_pop:
    movl $1, %edi
    call cc_pop_scope
.Lrc_fn_body_next:
    movl AN_NEXT(%r13), %ebx
    jmp .Lrc_fn_body

.Lrc_done:
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

cc_resolve_block:
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    incl cc_scope_depth(%rip)
    call cc_node_ptr
    movl AN_C0(%rax), %ebx
.Lrb_loop:
    cmpl $-1, %ebx
    je .Lrb_done
    movl %ebx, %edi
    call cc_resolve_stmt
    movl %ebx, %edi
    call cc_node_ptr
    movl AN_NEXT(%rax), %ebx
    jmp .Lrb_loop
.Lrb_done:
    movl cc_scope_depth(%rip), %edi
    call cc_pop_scope
    decl cc_scope_depth(%rip)
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

cc_resolve_stmt:
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    movl %edi, %ebx
    call cc_node_ptr
    movq %rax, %r12
    movl AN_KIND(%r12), %ecx

    cmpl $NODE_VAR_DECL,  %ecx; je .Lrs_vardecl
    cmpl $NODE_ASSIGN,       %ecx; je .Lrs_assign
    cmpl $NODE_INDEX_ASSIGN, %ecx; je .Lrs_idx_assign
    cmpl $NODE_IF,        %ecx; je .Lrs_if
    cmpl $NODE_WHILE,     %ecx; je .Lrs_while
    cmpl $NODE_BREAK,     %ecx; je .Lrs_loop_kw
    cmpl $NODE_CONTINUE,  %ecx; je .Lrs_loop_kw
    cmpl $NODE_RETURN,    %ecx; je .Lrs_ret
    cmpl $NODE_WRITE,     %ecx; je .Lrs_write
    cmpl $NODE_CALL_STMT, %ecx; je .Lrs_call_stmt
    cmpl $NODE_BLOCK,     %ecx; je .Lrs_block
    jmp .Lrs_done

.Lrs_vardecl:
    # Resolve initializer BEFORE adding symbol (disallows `var x: i64 = x;`)
    movl AN_C0(%r12), %edi
    call cc_resolve_expr
    movq AN_VAL(%r12), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    movl cc_scope_depth(%rip), %edx
    call cc_sym_find_var
    testl %eax, %eax
    js .Lrs_vd_add
    movl $108, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    movq $-1, AN_VAL(%r12)
    jmp .Lrs_done
.Lrs_vd_add:
    movl $SYM_VAR, %edi
    cmpl $0, AN_EXTRA(%r12)
    jne .Lrs_vd_arr
    cmpl $0, AN_FLAGS(%r12)
    je .Lrs_vd_kind_ok
    movl $SYM_CONST, %edi
    jmp .Lrs_vd_kind_ok
.Lrs_vd_arr:
    movl $SYM_ARRAY, %edi
.Lrs_vd_kind_ok:
    movl AN_TYPE(%r12), %esi
    movl cc_scope_depth(%rip), %edx
    movl cc_cur_func_id(%rip), %ecx
    movq %r12, %r8
    call cc_sym_add
    movq %rax, AN_VAL(%r12)
    testl %eax, %eax
    js .Lrs_done
    imull $SYM_SIZE, %eax, %eax
    leaq sym_buf(%rip), %rcx
    addq %rax, %rcx
    movl AN_EXTRA(%r12), %edx
    movl %edx, SY_ARRLEN(%rcx)
    cmpl $0, AN_FLAGS(%r12)
    je .Lrs_done
    orl $SYM_FLAG_CONST, SY_FLAGS(%rcx)
    jmp .Lrs_done

.Lrs_assign:
    movq AN_VAL(%r12), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    movl $1, %edx                # any active scope >= 1
    call cc_sym_find_var
    testl %eax, %eax
    jns .Lrs_as_ok
    movl $109, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    movq $-1, AN_VAL(%r12)
    jmp .Lrs_as_rhs
.Lrs_as_ok:
    movq %rax, AN_VAL(%r12)
.Lrs_as_rhs:
    movl AN_C0(%r12), %edi
    call cc_resolve_expr
    jmp .Lrs_done

.Lrs_idx_assign:
    movq AN_VAL(%r12), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    movl $1, %edx
    call cc_sym_find_var
    testl %eax, %eax
    jns .Lrs_ia_ok
    movq AN_VAL(%r12), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    call cc_sym_find_sarr
    testl %eax, %eax
    jns .Lrs_ia_ok
    movl $109, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    movq $-1, AN_VAL(%r12)
    jmp .Lrs_ia_exprs
.Lrs_ia_ok:
    movq %rax, AN_VAL(%r12)
.Lrs_ia_exprs:
    movl AN_C0(%r12), %edi
    call cc_resolve_expr
    movl AN_C1(%r12), %edi
    call cc_resolve_expr
    jmp .Lrs_done

.Lrs_if:
    movl AN_C0(%r12), %edi
    call cc_resolve_expr
    movl AN_C1(%r12), %edi
    call cc_resolve_block
    movl AN_C2(%r12), %edi
    cmpl $-1, %edi
    je .Lrs_done
    call cc_resolve_stmt
    jmp .Lrs_done

.Lrs_while:
    movl AN_C0(%r12), %edi
    call cc_resolve_expr
    incl cc_loop_depth(%rip)
    movl AN_C1(%r12), %edi
    call cc_resolve_block
    decl cc_loop_depth(%rip)
    jmp .Lrs_done

.Lrs_loop_kw:
    cmpl $0, cc_loop_depth(%rip)
    jg .Lrs_done
    movl $110, %edi              # E110: break/continue outside while
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Lrs_done

.Lrs_ret:
    movl AN_C0(%r12), %edi
    cmpl $-1, %edi
    je .Lrs_done
    call cc_resolve_expr
    jmp .Lrs_done

.Lrs_write:
    movl AN_C0(%r12), %edi
    call cc_resolve_expr
    jmp .Lrs_done

.Lrs_call_stmt:
    movl AN_C0(%r12), %edi
    call cc_resolve_expr
    jmp .Lrs_done

.Lrs_block:
    movl %ebx, %edi
    call cc_resolve_block

.Lrs_done:
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

cc_resolve_expr:
    cmpl $-1, %edi
    je .Lre_early
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    movl %edi, %ebx
    call cc_node_ptr
    movq %rax, %r12
    movl AN_KIND(%r12), %ecx

    cmpl $NODE_IDENT,  %ecx; je .Lre_ident
    cmpl $NODE_UNARY,  %ecx; je .Lre_unary
    cmpl $NODE_BINARY, %ecx; je .Lre_binary
    cmpl $NODE_CALL,       %ecx; je .Lre_call
    cmpl $NODE_INDEX,      %ecx; je .Lre_index
    cmpl $NODE_ARRAY_INIT, %ecx; je .Lre_arr_init
    cmpl $NODE_ARRAY_FILL, %ecx; je .Lre_unary
    jmp .Lre_done

.Lre_ident:
    movq AN_VAL(%r12), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    movl $1, %edx
    call cc_sym_find_var
    testl %eax, %eax
    jns .Lre_id_ok
    movq AN_VAL(%r12), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    call cc_sym_find_sarr
    testl %eax, %eax
    jns .Lre_id_ok
    movl $109, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    movq $-1, AN_VAL(%r12)
    jmp .Lre_done
.Lre_id_ok:
    movq %rax, AN_VAL(%r12)
    jmp .Lre_done

.Lre_unary:
    movl AN_C0(%r12), %edi
    call cc_resolve_expr
    jmp .Lre_done

.Lre_binary:
    movl AN_C0(%r12), %edi
    call cc_resolve_expr
    movl AN_C1(%r12), %edi
    call cc_resolve_expr
    jmp .Lre_done

.Lre_call:
    movq AN_VAL(%r12), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    call cc_sym_find_func
    testl %eax, %eax
    jns .Lre_call_ok
    movq AN_VAL(%r12), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    call cc_find_builtin
    cmpl $-100, %eax
    jle .Lre_call_bi
    movl $109, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    movq $-1, AN_VAL(%r12)
    jmp .Lre_call_args
.Lre_call_bi:
    movslq %eax, %rax
.Lre_call_ok:
    movq %rax, AN_VAL(%r12)
.Lre_call_args:
    movl AN_C0(%r12), %ebx
.Lre_arg_loop:
    cmpl $-1, %ebx
    je .Lre_done
    movl %ebx, %edi
    call cc_resolve_expr
    movl %ebx, %edi
    call cc_node_ptr
    movl AN_NEXT(%rax), %ebx
    jmp .Lre_arg_loop

.Lre_index:
    movq AN_VAL(%r12), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    movl $1, %edx
    call cc_sym_find_var
    testl %eax, %eax
    jns .Lre_idx_ok
    movq AN_VAL(%r12), %rcx
    movl %ecx, %esi
    shrq $32, %rcx
    movl %ecx, %edi
    call cc_sym_find_sarr
    testl %eax, %eax
    jns .Lre_idx_ok
    movl $109, %edi
    movl $DIAG_CODE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    movq $-1, AN_VAL(%r12)
    jmp .Lre_idx_expr
.Lre_idx_ok:
    movq %rax, AN_VAL(%r12)
.Lre_idx_expr:
    movl AN_C0(%r12), %edi
    call cc_resolve_expr
    jmp .Lre_done

.Lre_arr_init:
    movl AN_C0(%r12), %ebx
.Lre_ai_loop:
    cmpl $-1, %ebx
    je .Lre_done
    movl %ebx, %edi
    call cc_resolve_expr
    movl %ebx, %edi
    call cc_node_ptr
    movl AN_NEXT(%rax), %ebx
    jmp .Lre_ai_loop

.Lre_done:
    addq $8, %rsp
    popq %r12
    popq %rbx
.Lre_early:
    ret

# cc_stmt_returns(edi = ASTNode idx) -> eax = 1 if definitely returns, else 0
cc_stmt_returns:
    cmpl $-1, %edi
    je .Lsr_no
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    call cc_node_ptr
    movq %rax, %r12
    movl AN_KIND(%r12), %ecx
    cmpl $NODE_RETURN, %ecx
    je .Lsr_yes_p
    cmpl $NODE_BLOCK, %ecx
    je .Lsr_block
    cmpl $NODE_IF, %ecx
    je .Lsr_if
    jmp .Lsr_no_p
.Lsr_block:
    movl AN_C0(%r12), %ebx
.Lsr_bloop:
    cmpl $-1, %ebx
    je .Lsr_no_p
    movl %ebx, %edi
    call cc_stmt_returns
    testl %eax, %eax
    jnz .Lsr_yes_p
    movl %ebx, %edi
    call cc_node_ptr
    movl AN_NEXT(%rax), %ebx
    jmp .Lsr_bloop
.Lsr_if:
    cmpl $-1, AN_C2(%r12)
    je .Lsr_no_p
    movl AN_C1(%r12), %edi
    call cc_stmt_returns
    testl %eax, %eax
    jz .Lsr_no_p
    movl AN_C2(%r12), %edi
    call cc_stmt_returns
    testl %eax, %eax
    jz .Lsr_no_p
.Lsr_yes_p:
    movl $1, %eax
    jmp .Lsr_ret
.Lsr_no_p:
    xorl %eax, %eax
.Lsr_ret:
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret
.Lsr_no:
    xorl %eax, %eax
    ret

# ---------------------------------------------------------------------------
# Internal parser state & read-only keyword table
# ---------------------------------------------------------------------------
.section .bss
.align 4
cc_tok_pos:      .space 4
cc_overflow:     .space 4
cc_loop_depth:   .space 4
cc_scope_depth:  .space 4
cc_cur_func_sym: .space 4
cc_cur_func_id:  .space 4
cc_func_counter: .space 4
cc_main_found:   .space 4
cc_last_arrlen:  .space 4
cc_sarr_tail:    .space 4

.section .rodata
tag_code_v1:  .asciz "CODE_v1"
str_main:     .ascii "main"
det_exp_type: .asciz "expected i64, u8, bool, void, or array[T, N]"
det_exp_func: .asciz "top-level items must be 'function' or array declarations"
det_exp_sarr: .asciz "top-level declarations must have type array[T, N]"
det_exp_expr: .asciz "expected expression"

kw_function: .ascii "function"
kw_var:      .ascii "var"
kw_const:    .ascii "const"
kw_return:   .ascii "return"
kw_if:       .ascii "if"
kw_else:     .ascii "else"
kw_while:    .ascii "while"
kw_break:    .ascii "break"
kw_continue: .ascii "continue"
kw_write:    .ascii "write"
kw_true:     .ascii "true"
kw_false:    .ascii "false"
kw_i64:      .ascii "i64"
kw_u8:       .ascii "u8"
kw_bool:     .ascii "bool"
kw_void:     .ascii "void"
kw_array:    .ascii "array"

.align 8
kw_table:
    .long TOK_FUNCTION, 8; .quad kw_function
    .long TOK_VAR,      3; .quad kw_var
    .long TOK_CONST,    5; .quad kw_const
    .long TOK_RETURN,   6; .quad kw_return
    .long TOK_IF,       2; .quad kw_if
    .long TOK_ELSE,     4; .quad kw_else
    .long TOK_WHILE,    5; .quad kw_while
    .long TOK_BREAK,    5; .quad kw_break
    .long TOK_CONTINUE, 8; .quad kw_continue
    .long TOK_WRITE,    5; .quad kw_write
    .long TOK_TRUE,     4; .quad kw_true
    .long TOK_FALSE,    5; .quad kw_false
    .long TOK_I64,      3; .quad kw_i64
    .long TOK_U8,       2; .quad kw_u8
    .long TOK_BOOL,     4; .quad kw_bool
    .long TOK_VOID,     4; .quad kw_void
    .long TOK_ARRAY,    5; .quad kw_array
    .long 0,            0; .quad 0

.section .note.GNU-stack,"",@progbits
