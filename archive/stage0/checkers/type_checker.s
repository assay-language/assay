# Assay Stage-0: Stage 2 — TYPE CHECKER
# Matches docs/SPEC.md §1, §3, §5 and docs/STAGE0.md §5.
# Reads: ast_buf, sym_buf, id1_val (never mutates AST!).
# Writes: type_buf (1-to-1 with ast_buf), id2_val, stage2_status.
# Returns: 0 = PASS, 3 = E2xx rejected.

.section .text

.globl type_checker_run

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
.equ DIAG_TYPE,       2
.equ STAGE_PASS,      1
.equ STAGE_FAIL,      2

.equ TYPE_ERR,       -1
.equ TYPE_VOID,       0
.equ TYPE_I64,        1
.equ TYPE_U8,         2
.equ TYPE_BOOL,       3

.equ AST_SIZE,        64
.equ SYM_SIZE,        64
.equ TYPE_ENTRY_SIZE, 32

# ASTNode offsets (64 B)
.equ AN_KIND,         0
.equ AN_FLAGS,        4
.equ AN_LINE,         8
.equ AN_COL,          12
.equ AN_LEN,          16
.equ AN_TYPE,         20
.equ AN_VAL,          24
.equ AN_C0,           32
.equ AN_C1,           36
.equ AN_C2,           40
.equ AN_NEXT,         48
.equ AN_EXTRA,        56

# ASTNode kinds
.equ NODE_PROGRAM,    1
.equ NODE_FUNC,       2
.equ NODE_PARAM,      3
.equ NODE_BLOCK,      4
.equ NODE_VAR_DECL,   5
.equ NODE_ASSIGN,     6
.equ NODE_IF,         7
.equ NODE_WHILE,      8
.equ NODE_BREAK,      9
.equ NODE_CONTINUE,   10
.equ NODE_RETURN,     11
.equ NODE_WRITE,      12
.equ NODE_CALL_STMT,    13
.equ NODE_STATIC_ARRAY, 14
.equ NODE_INDEX_ASSIGN, 15
.equ NODE_INT,          20
.equ NODE_BOOL,       21
.equ NODE_IDENT,      22
.equ NODE_UNARY,      23
.equ NODE_BINARY,     24
.equ NODE_CALL,       25
.equ NODE_INDEX,      26
.equ NODE_ARRAY_INIT, 27
.equ NODE_ARRAY_FILL, 28

# Token operator kinds (shared with code_checker.s)
.equ TOK_PLUS,        48
.equ TOK_MINUS,       49
.equ TOK_STAR,        50
.equ TOK_SLASH,       51
.equ TOK_PERCENT,     52
.equ TOK_EQ,          53
.equ TOK_NE,          54
.equ TOK_LT,          55
.equ TOK_LE,          56
.equ TOK_GT,          57
.equ TOK_GE,          58
.equ TOK_AND,         59
.equ TOK_OR,          60
.equ TOK_NOT,         61
.equ TOK_BIT_AND,     64
.equ TOK_BIT_OR,      65
.equ TOK_BIT_XOR,     66
.equ TOK_BIT_NOT,     67
.equ TOK_SHL,         68
.equ TOK_SHR,         69

# Symbol offsets (64 B)
.equ SY_KIND,         0
.equ SY_TYPE,         4
.equ SY_SLOT,         16
.equ SY_FLAGS,        20
.equ SY_AST,          44
.equ SY_ARRLEN,       48
.equ SYM_VAR,          1
.equ SYM_CONST,        2
.equ SYM_PARAM,        3
.equ SYM_FUNC,         4
.equ SYM_ARRAY,        5
.equ SYM_STATIC_ARRAY, 6
.equ SYM_FLAG_CONST,   2

# TypeEntry offsets (32 B)
.equ TE_TYPE,         0
.equ TE_BYTES,        4
.equ TE_IS_CONST,     8
.equ TE_CONST_EXPR,   12
.equ TE_CONST_VAL,    16
.equ TE_ARRLEN,       24

# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

# type_checker_run() -> eax = 0 (PASS), 3 (E2xx rejected)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
type_checker_run:
    pushq %rbx
    pushq %r12
    pushq %r13
    movl err_count(%rip), %ebx   # snapshot starting errors

    # Zero type_buf entries for [0..ast_count)
    leaq type_buf(%rip), %rdi
    movl ast_count(%rip), %ecx
    imull $(TYPE_ENTRY_SIZE / 8), %ecx, %ecx
    xorl %eax, %eax
    rep stosq

    movl ast_root(%rip), %edi
    cmpl $-1, %edi
    je .Ltc_fail
    call tc_node_ptr
    movl AN_C1(%rax), %r12d      # first NODE_STATIC_ARRAY
.Ltc_sarr_loop:
    cmpl $-1, %r12d
    je .Ltc_funcs_start
    movl %r12d, %edi
    call tc_check_array_decl
    movl %r12d, %edi
    call tc_node_ptr
    movl AN_NEXT(%rax), %r12d
    jmp .Ltc_sarr_loop

.Ltc_funcs_start:
    movl ast_root(%rip), %edi
    call tc_node_ptr
    movl AN_C0(%rax), %r12d      # first NODE_FUNC

.Ltc_func_loop:
    cmpl $-1, %r12d
    je .Ltc_check_errs
    movl %r12d, %edi
    call tc_check_func
    movl %r12d, %edi
    call tc_node_ptr
    movl AN_NEXT(%rax), %r12d
    jmp .Ltc_func_loop

.Ltc_check_errs:
    cmpl %ebx, err_count(%rip)
    jne .Ltc_fail

    # Compute ID2 = fnv1a(id1_val, "TYPE_v1", type_buf[0..ast_count*32])
    movq id1_val(%rip), %rdi
    leaq tag_type_v1(%rip), %rsi
    call hash_cstr
    movq %rax, %rdi
    leaq type_buf(%rip), %rsi
    movl ast_count(%rip), %edx
    imull $TYPE_ENTRY_SIZE, %edx, %edx
    call hash_bytes
    movq %rax, id2_val(%rip)

    movl $STAGE_PASS, stage2_status(%rip)
    xorl %eax, %eax
    jmp .Ltc_ret

.Ltc_fail:
    movl $STAGE_FAIL, stage2_status(%rip)
    movl $3, %eax

.Ltc_ret:
    popq %r13
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

tc_node_ptr:
    imull $AST_SIZE, %edi, %eax
    leaq ast_buf(%rip), %rcx
    addq %rcx, %rax
    ret

tc_sym_ptr:
    imull $SYM_SIZE, %edi, %eax
    leaq sym_buf(%rip), %rcx
    addq %rcx, %rax
    ret

tc_type_ptr:
    imull $TYPE_ENTRY_SIZE, %edi, %eax
    leaq type_buf(%rip), %rcx
    addq %rcx, %rax
    ret

# tc_type_bytes(edi = type_id) -> eax = logical byte size (i64=8, u8=1, bool=1, void=0)
tc_type_bytes:
    cmpl $TYPE_I64,  %edi; je .Ltb_8
    cmpl $TYPE_U8,   %edi; je .Ltb_1
    cmpl $TYPE_BOOL, %edi; je .Ltb_1
    xorl %eax, %eax
    ret
.Ltb_8: movl $8, %eax; ret
.Ltb_1: movl $1, %eax; ret

# tc_is_numeric(edi = type_id) -> eax = 1 if i64 or u8
tc_is_numeric:
    cmpl $TYPE_I64, %edi; je .Lnum_y
    cmpl $TYPE_U8,  %edi; je .Lnum_y
    xorl %eax, %eax
    ret
.Lnum_y: movl $1, %eax; ret

# tc_write_type(edi=node_idx, esi=type_id, edx=is_const, ecx=is_const_expr, r8=const_val)
tc_write_type:
    pushq %rbx
    pushq %r12
    subq $8, %rsp
    movl %edi, %r12d
    movl %esi, %ebx
    call tc_type_ptr
    movl %ebx, TE_TYPE(%rax)
    movl %edx, TE_IS_CONST(%rax)
    movl %ecx, TE_CONST_EXPR(%rax)
    movq %r8,  TE_CONST_VAL(%rax)
    pushq %rax
    movl %ebx, %edi
    call tc_type_bytes
    popq %rcx
    movl %eax, TE_BYTES(%rcx)
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Function & statement checking
# ---------------------------------------------------------------------------

tc_check_func:
    pushq %rbx
    pushq %r12
    pushq %r13
    movl %edi, %ebx
    call tc_node_ptr
    movq %rax, %r12

    movl AN_TYPE(%r12), %eax
    movl %eax, tc_cur_ret_type(%rip)

    # Check params cannot be void (E205)
    movl AN_C0(%r12), %r13d
.Ltcf_param:
    cmpl $-1, %r13d
    je .Ltcf_body
    movl %r13d, %edi
    call tc_node_ptr
    cmpl $TYPE_VOID, AN_TYPE(%rax)
    jne .Ltcf_pnext
    pushq %rax
    movl $205, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    popq %rax
.Ltcf_pnext:
    movl AN_NEXT(%rax), %r13d
    jmp .Ltcf_param

.Ltcf_body:
    movl AN_C1(%r12), %edi
    cmpl $-1, %edi
    je .Ltcf_done
    call tc_check_block
.Ltcf_done:
    popq %r13
    popq %r12
    popq %rbx
    ret

tc_check_block:
    pushq %rbx
    call tc_node_ptr
    movl AN_C0(%rax), %ebx
.Ltcb_loop:
    cmpl $-1, %ebx
    je .Ltcb_done
    movl %ebx, %edi
    call tc_check_stmt
    movl %ebx, %edi
    call tc_node_ptr
    movl AN_NEXT(%rax), %ebx
    jmp .Ltcb_loop
.Ltcb_done:
    popq %rbx
    ret

tc_check_stmt:
    pushq %rbx
    pushq %r12
    pushq %r13
    movl %edi, %ebx
    call tc_node_ptr
    movq %rax, %r12
    movl AN_KIND(%r12), %ecx

    cmpl $NODE_VAR_DECL,  %ecx; je .Ltcs_vardecl
    cmpl $NODE_ASSIGN,       %ecx; je .Ltcs_assign
    cmpl $NODE_INDEX_ASSIGN, %ecx; je .Ltcs_idx_assign
    cmpl $NODE_IF,        %ecx; je .Ltcs_if
    cmpl $NODE_WHILE,     %ecx; je .Ltcs_while
    cmpl $NODE_RETURN,    %ecx; je .Ltcs_return
    cmpl $NODE_WRITE,     %ecx; je .Ltcs_write
    cmpl $NODE_CALL_STMT, %ecx; je .Ltcs_call_stmt
    cmpl $NODE_BLOCK,     %ecx; je .Ltcs_block
    jmp .Ltcs_done

.Ltcs_vardecl:
    cmpl $0, AN_EXTRA(%r12)
    je .Ltcs_vd_scalar
    movl %ebx, %edi
    call tc_check_array_decl
    jmp .Ltcs_done
.Ltcs_vd_scalar:
    movl AN_TYPE(%r12), %r13d    # declared type
    cmpl $TYPE_VOID, %r13d
    jne .Ltcs_vd_init
    movl $205, %edi              # E205: void var
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
.Ltcs_vd_init:
    movl AN_C0(%r12), %edi
    movl %r13d, %esi             # expected type (adapts bare int literal -> u8!)
    movl $1, %edx                # value context
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltcs_vd_rec
    cmpl $TYPE_VOID, %r13d
    je .Ltcs_vd_rec
    cmpl %r13d, %eax
    je .Ltcs_vd_rec
    # E210: initializer type mismatch
    movl AN_C0(%r12), %edi
    call tc_node_ptr
    movl $210, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    leaq det_init_mis(%rip), %r9
    call diag_add_error
.Ltcs_vd_rec:
    # Store decl type entry on NODE_VAR_DECL itself
    movl %ebx, %edi
    movl %r13d, %esi
    movl AN_FLAGS(%r12), %edx    # is_const
    xorl %ecx, %ecx
    xorq %r8, %r8
    call tc_write_type
    jmp .Ltcs_done

.Ltcs_assign:
    movl $TYPE_ERR, %r13d
    movl AN_VAL(%r12), %edi      # sym_idx
    cmpl $0, %edi
    jl .Ltcs_as_rhs
    call tc_sym_ptr
    movl SY_TYPE(%rax), %r13d
    cmpl $SYM_ARRAY, SY_KIND(%rax)
    je .Ltcs_as_is_arr
    cmpl $SYM_STATIC_ARRAY, SY_KIND(%rax)
    je .Ltcs_as_is_arr
    cmpl $SYM_CONST, SY_KIND(%rax)
    jne .Ltcs_as_rhs
    # E203: cannot reassign const!
    movl $203, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    leaq det_is_const(%rip), %r9
    call diag_add_error
    jmp .Ltcs_as_rhs
.Ltcs_as_is_arr:
    movl $217, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
.Ltcs_as_rhs:
    movl AN_C0(%r12), %edi
    movl %r13d, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltcs_done
    cmpl $0, AN_VAL(%r12)
    jl .Ltcs_done
    cmpl %r13d, %eax
    je .Ltcs_done
    movl AN_C0(%r12), %edi
    call tc_node_ptr
    movl $210, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Ltcs_done

.Ltcs_idx_assign:
    movl $TYPE_ERR, %r13d
    movl AN_VAL(%r12), %edi
    cmpl $0, %edi
    jl .Ltcs_ia_idx
    call tc_sym_ptr
    movl SY_KIND(%rax), %ecx
    cmpl $SYM_ARRAY, %ecx
    je .Ltcs_ia_sym_ok
    cmpl $SYM_STATIC_ARRAY, %ecx
    je .Ltcs_ia_sym_ok
    movl $217, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Ltcs_ia_idx
.Ltcs_ia_sym_ok:
    movl SY_TYPE(%rax), %r13d
    testl $SYM_FLAG_CONST, SY_FLAGS(%rax)
    jz .Ltcs_ia_idx
    movl $218, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
.Ltcs_ia_idx:
    movl AN_C0(%r12), %edi
    movl $TYPE_I64, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltcs_ia_rhs
    cmpl $TYPE_I64, %eax
    je .Ltcs_ia_rhs
    movl AN_C0(%r12), %edi
    call tc_node_ptr
    movl $216, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
.Ltcs_ia_rhs:
    movl AN_C1(%r12), %edi
    movl %r13d, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltcs_done
    cmpl $TYPE_ERR, %r13d
    je .Ltcs_done
    cmpl %r13d, %eax
    je .Ltcs_done
    movl AN_C1(%r12), %edi
    call tc_node_ptr
    movl $210, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Ltcs_done

.Ltcs_if:
    movl AN_C0(%r12), %edi
    movl $TYPE_BOOL, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltcs_if_body
    cmpl $TYPE_BOOL, %eax
    je .Ltcs_if_body
    movl AN_C0(%r12), %edi
    call tc_node_ptr
    movl $201, %edi              # E201: condition must be bool
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    leaq det_cond_bool(%rip), %r9
    call diag_add_error
.Ltcs_if_body:
    movl AN_C1(%r12), %edi
    call tc_check_block
    movl AN_C2(%r12), %edi
    cmpl $-1, %edi
    je .Ltcs_done
    call tc_check_stmt
    jmp .Ltcs_done

.Ltcs_while:
    movl AN_C0(%r12), %edi
    movl $TYPE_BOOL, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltcs_wh_body
    cmpl $TYPE_BOOL, %eax
    je .Ltcs_wh_body
    movl AN_C0(%r12), %edi
    call tc_node_ptr
    movl $201, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    leaq det_cond_bool(%rip), %r9
    call diag_add_error
.Ltcs_wh_body:
    movl AN_C1(%r12), %edi
    call tc_check_block
    jmp .Ltcs_done

.Ltcs_return:
    movl tc_cur_ret_type(%rip), %r13d
    cmpl $-1, AN_C0(%r12)
    je .Ltcs_ret_bare
    # return <expr>;
    cmpl $TYPE_VOID, %r13d
    jne .Ltcs_ret_check_expr
    # E212: returning value from void function
    movl AN_C0(%r12), %edi
    call tc_node_ptr
    movl $212, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    leaq det_void_ret(%rip), %r9
    call diag_add_error
    movl AN_C0(%r12), %edi
    movl $TYPE_ERR, %esi
    movl $1, %edx
    call tc_check_expr
    jmp .Ltcs_done
.Ltcs_ret_check_expr:
    movl AN_C0(%r12), %edi
    movl %r13d, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltcs_done
    cmpl %r13d, %eax
    je .Ltcs_done
    movl AN_C0(%r12), %edi
    call tc_node_ptr
    movl $208, %edi              # E208: return type mismatch
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Ltcs_done
.Ltcs_ret_bare:
    cmpl $TYPE_VOID, %r13d
    je .Ltcs_done
    movl $212, %edi              # E212: missing return value
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Ltcs_done

.Ltcs_write:
    movl AN_C0(%r12), %edi
    movl $TYPE_I64, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltcs_done
    cmpl $TYPE_I64, %eax
    je .Ltcs_done
    movl AN_C0(%r12), %edi
    call tc_node_ptr
    movl $209, %edi              # E209: write() requires i64
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    leaq det_write_i64(%rip), %r9
    call diag_add_error
    jmp .Ltcs_done

.Ltcs_call_stmt:
    movl AN_C0(%r12), %edi
    movl $TYPE_ERR, %esi
    xorl %edx, %edx              # statement context (void allowed!)
    call tc_check_expr
    jmp .Ltcs_done

.Ltcs_block:
    movl %ebx, %edi
    call tc_check_block

.Ltcs_done:
    popq %r13
    popq %r12
    popq %rbx
    ret

# tc_check_array_decl(edi = NODE_VAR_DECL or NODE_STATIC_ARRAY idx)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
tc_check_array_decl:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movl %edi, %ebx
    call tc_node_ptr
    movq %rax, %r12
    movl AN_TYPE(%r12), %r13d
    movl AN_EXTRA(%r12), %r14d

    cmpl $TYPE_VOID, %r13d
    jne .Ltcad_init
    movl $213, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error

.Ltcad_init:
    movl AN_C0(%r12), %edi
    cmpl $-1, %edi
    je .Ltcad_rec
    call tc_node_ptr
    movq %rax, %r15
    movl AN_EXTRA(%r15), %eax
    cmpl %r14d, %eax
    je .Ltcad_kind
    movl $214, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r15), %edx
    movl AN_COL(%r15), %ecx
    movl AN_LEN(%r15), %r8d
    xorq %r9, %r9
    call diag_add_error

.Ltcad_kind:
    cmpl $NODE_ARRAY_FILL, AN_KIND(%r15)
    je .Ltcad_fill
    movl AN_C0(%r15), %r15d
.Ltcad_elem_loop:
    cmpl $-1, %r15d
    je .Ltcad_rec
    movl %r15d, %edi
    movl %r13d, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltcad_elem_next
    cmpl $TYPE_VOID, %r13d
    je .Ltcad_elem_next
    cmpl %r13d, %eax
    je .Ltcad_elem_next
    movl %r15d, %edi
    call tc_node_ptr
    movl $215, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
.Ltcad_elem_next:
    movl %r15d, %edi
    call tc_node_ptr
    movl AN_NEXT(%rax), %r15d
    jmp .Ltcad_elem_loop

.Ltcad_fill:
    movl AN_C0(%r15), %edi
    movl %r13d, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltcad_rec
    cmpl $TYPE_VOID, %r13d
    je .Ltcad_rec
    cmpl %r13d, %eax
    je .Ltcad_rec
    movl AN_C0(%r15), %edi
    call tc_node_ptr
    movl $215, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error

.Ltcad_rec:
    movl %ebx, %edi
    call tc_type_ptr
    movl %r13d, TE_TYPE(%rax)
    movl AN_FLAGS(%r12), %ecx
    movl %ecx, TE_IS_CONST(%rax)
    movl %r14d, TE_ARRLEN(%rax)
    pushq %rax
    movl %r13d, %edi
    call tc_type_bytes
    imull %r14d, %eax
    popq %rcx
    movl %eax, TE_BYTES(%rcx)

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Expression type checker + safe constant folder
# tc_check_expr(edi=node_idx, esi=expected_type, edx=need_value) -> eax=resolved TYPE_*
# ---------------------------------------------------------------------------
tc_check_expr:
    cmpl $-1, %edi
    je .Ltce_err_early
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp               # 6 pushes (48) + 24 + ret (8) = 80 (16-aligned)

    movl %edi, %ebx              # node_idx
    movl %esi, %r13d             # expected_type
    movl %edx, %r14d             # need_value (1=value context, 0=call stmt)
    call tc_node_ptr
    movq %rax, %r12              # node*
    movl AN_KIND(%r12), %ecx

    cmpl $NODE_INT,    %ecx; je .Ltce_int
    cmpl $NODE_BOOL,   %ecx; je .Ltce_bool
    cmpl $NODE_IDENT,  %ecx; je .Ltce_ident
    cmpl $NODE_UNARY,  %ecx; je .Ltce_unary
    cmpl $NODE_BINARY, %ecx; je .Ltce_binary
    cmpl $NODE_CALL,   %ecx; je .Ltce_call
    cmpl $NODE_INDEX,  %ecx; je .Ltce_index
    jmp .Ltce_ret_err

.Ltce_int:
    movq AN_VAL(%r12), %r8       # literal value
    movl $TYPE_I64, %esi
    cmpl $TYPE_U8, %r13d
    jne .Ltce_int_set
    # Bare integer literal targeting u8 -> validate 0..255!
    cmpq $255, %r8
    jbe .Ltce_int_u8_ok
    movl $204, %edi              # E204: out of range for u8
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    leaq det_u8_range(%rip), %r9
    call diag_add_error
    movl $TYPE_ERR, %esi
    jmp .Ltce_int_err
.Ltce_int_u8_ok:
    movl $TYPE_U8, %esi
.Ltce_int_set:
    movl %esi, %r15d
    movl %ebx, %edi
    xorl %edx, %edx              # is_const var = 0
    movl $1, %ecx                # is_const_expr = 1
    call tc_write_type
    movl %r15d, %eax
    jmp .Ltce_done
.Ltce_int_err:
    movl %ebx, %edi
    movl $TYPE_ERR, %esi
    xorl %edx, %edx
    xorl %ecx, %ecx
    xorq %r8, %r8
    call tc_write_type
    movl $TYPE_ERR, %eax
    jmp .Ltce_done

.Ltce_bool:
    movl %ebx, %edi
    movl $TYPE_BOOL, %esi
    xorl %edx, %edx
    movl $1, %ecx
    movq AN_VAL(%r12), %r8
    call tc_write_type
    movl $TYPE_BOOL, %eax
    jmp .Ltce_done

.Ltce_ident:
    movl AN_VAL(%r12), %edi
    cmpl $0, %edi
    jl .Ltce_ret_err
    call tc_sym_ptr
    movl SY_KIND(%rax), %ecx
    cmpl $SYM_ARRAY, %ecx
    je .Ltce_id_is_arr
    cmpl $SYM_STATIC_ARRAY, %ecx
    je .Ltce_id_is_arr
    movl SY_TYPE(%rax), %r15d
    xorl %edx, %edx
    cmpl $SYM_CONST, %ecx
    jne .Ltce_id_write
    movl $1, %edx
.Ltce_id_write:
    movl %ebx, %edi
    movl %r15d, %esi
    xorl %ecx, %ecx
    xorq %r8, %r8
    call tc_write_type
    movl %r15d, %eax
    jmp .Ltce_done
.Ltce_id_is_arr:
    movl $217, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Ltce_ret_err

.Ltce_index:
    movl AN_VAL(%r12), %edi
    cmpl $0, %edi
    jl .Ltce_ret_err
    call tc_sym_ptr
    movl SY_KIND(%rax), %ecx
    cmpl $SYM_ARRAY, %ecx
    je .Ltce_idx_sym_ok
    cmpl $SYM_STATIC_ARRAY, %ecx
    je .Ltce_idx_sym_ok
    movl $217, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Ltce_ret_err
.Ltce_idx_sym_ok:
    movl SY_TYPE(%rax), %r15d
    xorl %edx, %edx
    testl $SYM_FLAG_CONST, SY_FLAGS(%rax)
    jz .Ltce_idx_chk_i
    movl $1, %edx
.Ltce_idx_chk_i:
    movl %edx, 0(%rsp)
    movl AN_C0(%r12), %edi
    movl $TYPE_I64, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltce_idx_write
    cmpl $TYPE_I64, %eax
    je .Ltce_idx_write
    movl AN_C0(%r12), %edi
    call tc_node_ptr
    movl $216, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
.Ltce_idx_write:
    movl %ebx, %edi
    movl %r15d, %esi
    movl 0(%rsp), %edx
    xorl %ecx, %ecx
    xorq %r8, %r8
    call tc_write_type
    movl %r15d, %eax
    jmp .Ltce_done

.Ltce_unary:
    movl AN_FLAGS(%r12), %ebp    # TOK_MINUS, TOK_NOT, or TOK_BIT_NOT
    movl AN_C0(%r12), %edi
    cmpl $TOK_NOT, %ebp
    je .Ltce_un_not
    cmpl $TOK_BIT_NOT, %ebp
    je .Ltce_un_bnot

    # Unary '-'
    movl %r13d, %esi             # propagate expected (so -1 targeting u8 triggers E204!)
    movl $1, %edx
    # If expected is u8 and operand is INT literal, check with i64 first then reject negative!
    cmpl $TYPE_U8, %r13d
    jne .Ltce_neg_check
    movl $TYPE_I64, %esi
.Ltce_neg_check:
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltce_ret_err
    movl %eax, %r15d
    movl %eax, %edi
    call tc_is_numeric
    testl %eax, %eax
    jnz .Ltce_neg_ok
    movl $202, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    leaq det_un_num(%rip), %r9
    call diag_add_error
    jmp .Ltce_ret_err
.Ltce_neg_ok:
    # Fold constant negation if child is const expr
    movl AN_C0(%r12), %edi
    call tc_type_ptr
    xorl %ecx, %ecx
    xorq %r8, %r8
    cmpl $0, TE_CONST_EXPR(%rax)
    je .Ltce_neg_store
    movl $1, %ecx
    movq TE_CONST_VAL(%rax), %r8
    negq %r8
    # If expected TYPE_U8, negative literal is out of range -> E204!
    cmpl $TYPE_U8, %r13d
    jne .Ltce_neg_store
    cmpq $255, %r8
    jbe .Ltce_neg_u8_ok
    movl $204, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    leaq det_u8_range(%rip), %r9
    call diag_add_error
    jmp .Ltce_ret_err
.Ltce_neg_u8_ok:
    movl $TYPE_U8, %r15d
.Ltce_neg_store:
    movl %ebx, %edi
    movl %r15d, %esi
    xorl %edx, %edx
    call tc_write_type
    movl %r15d, %eax
    jmp .Ltce_done

.Ltce_un_not:
    movl $TYPE_BOOL, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltce_ret_err
    cmpl $TYPE_BOOL, %eax
    je .Ltce_not_ok
    movl $202, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    leaq det_un_bool(%rip), %r9
    call diag_add_error
    jmp .Ltce_ret_err
.Ltce_not_ok:
    movl AN_C0(%r12), %edi
    call tc_type_ptr
    xorl %ecx, %ecx
    xorq %r8, %r8
    cmpl $0, TE_CONST_EXPR(%rax)
    je .Ltce_not_store
    movl $1, %ecx
    movq TE_CONST_VAL(%rax), %r8
    xorq $1, %r8
.Ltce_not_store:
    movl %ebx, %edi
    movl $TYPE_BOOL, %esi
    xorl %edx, %edx
    call tc_write_type
    movl $TYPE_BOOL, %eax
    jmp .Ltce_done

.Ltce_un_bnot:
    movl %r13d, %esi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltce_ret_err
    movl %eax, %r15d
    movl %eax, %edi
    call tc_is_numeric
    testl %eax, %eax
    jnz .Ltce_bnot_ok
    movl $202, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    leaq det_un_num(%rip), %r9
    call diag_add_error
    jmp .Ltce_ret_err
.Ltce_bnot_ok:
    movl AN_C0(%r12), %edi
    call tc_type_ptr
    xorl %ecx, %ecx
    xorq %r8, %r8
    cmpl $0, TE_CONST_EXPR(%rax)
    je .Ltce_bnot_store
    movl $1, %ecx
    movq TE_CONST_VAL(%rax), %r8
    notq %r8
    cmpl $TYPE_U8, %r15d
    jne .Ltce_bnot_store
    andq $0xff, %r8
.Ltce_bnot_store:
    movl %ebx, %edi
    movl %r15d, %esi
    xorl %edx, %edx
    call tc_write_type
    movl %r15d, %eax
    jmp .Ltce_done

.Ltce_binary:
    movl AN_FLAGS(%r12), %ebp    # TOK_* operator
    # Check left first with expected_type for arith/bitwise, none for eq/cmp, bool for logic
    movl $TYPE_ERR, %esi
    cmpl $TOK_AND, %ebp; je .Ltce_bin_lexp_b
    cmpl $TOK_OR,  %ebp; je .Ltce_bin_lexp_b
    movl %r13d, %esi
    cmpl $TOK_EQ, %ebp; jl .Ltce_bin_lgo
    cmpl $TOK_GE, %ebp; jle .Ltce_bin_lexp_n
    jmp .Ltce_bin_lgo
.Ltce_bin_lexp_b:
    movl $TYPE_BOOL, %esi
    jmp .Ltce_bin_lgo
.Ltce_bin_lexp_n:
    movl $TYPE_ERR, %esi
.Ltce_bin_lgo:
    movl AN_C0(%r12), %edi
    movl $1, %edx
    call tc_check_expr
    movl %eax, %r15d             # left type

    # Check right (if left is u8 and right is bare int literal, adapt!)
    movl AN_C1(%r12), %edi
    movl %r15d, %esi
    cmpl $TOK_AND, %ebp; je .Ltce_bin_rexp_b
    cmpl $TOK_OR,  %ebp; je .Ltce_bin_rexp_b
    jmp .Ltce_bin_rgo
.Ltce_bin_rexp_b:
    movl $TYPE_BOOL, %esi
.Ltce_bin_rgo:
    movl $1, %edx
    call tc_check_expr
    movl %eax, 0(%rsp)           # right type

    # Skip cascading error if either child failed
    cmpl $TYPE_ERR, %r15d
    je .Ltce_ret_err
    cmpl $TYPE_ERR, 0(%rsp)
    je .Ltce_ret_err

    # Also allow bare int literal on left to adapt to u8 on right? Keep strict: exact match!
    # Check operator class:
    cmpl $TOK_AND, %ebp; je .Ltce_bin_logic
    cmpl $TOK_OR,  %ebp; je .Ltce_bin_logic
    cmpl $TOK_EQ,  %ebp; je .Ltce_bin_eq
    cmpl $TOK_NE,  %ebp; je .Ltce_bin_eq
    cmpl $TOK_LT,  %ebp; je .Ltce_bin_cmp
    cmpl $TOK_LE,  %ebp; je .Ltce_bin_cmp
    cmpl $TOK_GT,  %ebp; je .Ltce_bin_cmp
    cmpl $TOK_GE,  %ebp; je .Ltce_bin_cmp
    # Otherwise arithmetic (+, -, *, /, %)
    cmpl 0(%rsp), %r15d
    jne .Ltce_bin_bad
    movl %r15d, %edi
    call tc_is_numeric
    testl %eax, %eax
    jz .Ltce_bin_bad
    # Result type = left type
    movl %r15d, 8(%rsp)
    jmp .Ltce_bin_fold

.Ltce_bin_logic:
    cmpl $TYPE_BOOL, %r15d
    jne .Ltce_bin_bad
    cmpl $TYPE_BOOL, 0(%rsp)
    jne .Ltce_bin_bad
    movl $TYPE_BOOL, 8(%rsp)
    jmp .Ltce_bin_fold

.Ltce_bin_eq:
    cmpl 0(%rsp), %r15d
    jne .Ltce_bin_bad
    cmpl $TYPE_VOID, %r15d
    je .Ltce_bin_bad
    movl $TYPE_BOOL, 8(%rsp)
    jmp .Ltce_bin_fold

.Ltce_bin_cmp:
    cmpl 0(%rsp), %r15d
    jne .Ltce_bin_bad
    movl %r15d, %edi
    call tc_is_numeric
    testl %eax, %eax
    jz .Ltce_bin_bad
    movl $TYPE_BOOL, 8(%rsp)
    jmp .Ltce_bin_fold

.Ltce_bin_bad:
    movl $202, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    leaq det_bin_mis(%rip), %r9
    call diag_add_error
    jmp .Ltce_ret_err

.Ltce_bin_fold:
    # Safe constant folding (NEVER divide/mod by 0 here; leave for memory_checker!)
    movl AN_C0(%r12), %edi
    call tc_type_ptr
    movq %rax, %r15
    movl AN_C1(%r12), %edi
    call tc_type_ptr
    movq %rax, %r14
    xorl %ecx, %ecx              # is_const_expr = 0
    xorq %r8, %r8
    cmpl $0, TE_CONST_EXPR(%r15)
    je .Ltce_bin_store
    cmpl $0, TE_CONST_EXPR(%r14)
    je .Ltce_bin_store
    movq TE_CONST_VAL(%r15), %rax
    movq TE_CONST_VAL(%r14), %r9
    cmpl $TOK_PLUS,    %ebp; je .Lf_add
    cmpl $TOK_MINUS,   %ebp; je .Lf_sub
    cmpl $TOK_STAR,    %ebp; je .Lf_mul
    cmpl $TOK_SLASH,   %ebp; je .Lf_div
    cmpl $TOK_PERCENT, %ebp; je .Lf_mod
    cmpl $TOK_BIT_AND, %ebp; je .Lf_band
    cmpl $TOK_BIT_OR,  %ebp; je .Lf_bor
    cmpl $TOK_BIT_XOR, %ebp; je .Lf_bxor
    cmpl $TOK_SHL,     %ebp; je .Lf_shl
    cmpl $TOK_SHR,     %ebp; je .Lf_shr
    jmp .Ltce_bin_store
.Lf_add:  addq %r9, %rax; movq %rax, %r8; movl $1, %ecx; jmp .Ltce_bin_mask
.Lf_sub:  subq %r9, %rax; movq %rax, %r8; movl $1, %ecx; jmp .Ltce_bin_mask
.Lf_mul:  imulq %r9, %rax; movq %rax, %r8; movl $1, %ecx; jmp .Ltce_bin_mask
.Lf_band: andq %r9, %rax; movq %rax, %r8; movl $1, %ecx; jmp .Ltce_bin_mask
.Lf_bor:  orq  %r9, %rax; movq %rax, %r8; movl $1, %ecx; jmp .Ltce_bin_mask
.Lf_bxor: xorq %r9, %rax; movq %rax, %r8; movl $1, %ecx; jmp .Ltce_bin_mask
.Lf_shl:  movq %r9, %rcx; shlq %cl, %rax; movq %rax, %r8; movl $1, %ecx; jmp .Ltce_bin_mask
.Lf_shr:  movq %r9, %rcx; shrq %cl, %rax; movq %rax, %r8; movl $1, %ecx; jmp .Ltce_bin_mask
.Lf_div:
    testq %r9, %r9
    jz .Ltce_bin_store           # leave unfolded for memory_checker E301!
    cqto
    idivq %r9
    movq %rax, %r8
    movl $1, %ecx
    jmp .Ltce_bin_mask
.Lf_mod:
    testq %r9, %r9
    jz .Ltce_bin_store           # leave unfolded for memory_checker E302!
    cqto
    idivq %r9
    movq %rdx, %r8
    movl $1, %ecx
.Ltce_bin_mask:
    cmpl $TYPE_U8, 8(%rsp)
    jne .Ltce_bin_store
    andq $0xff, %r8
.Ltce_bin_store:
    movl %ebx, %edi
    movl 8(%rsp), %esi
    xorl %edx, %edx
    call tc_write_type
    movl 8(%rsp), %eax
    jmp .Ltce_done

.Ltce_call:
    movl AN_VAL(%r12), %edi      # func sym_idx or built-in sentinel
    cmpl $-100, %edi
    jle .Ltce_builtin
    cmpl $0, %edi
    jl .Ltce_ret_err
    call tc_sym_ptr
    movq %rax, %r15              # func Symbol*
    movl SY_TYPE(%r15), %ebp     # ret_type
    movl SY_AST(%r15), %edi      # func ASTNode idx
    call tc_node_ptr
    movq %rax, 0(%rsp)           # func NODE_FUNC*
    jmp .Ltce_call_argc

.Ltce_builtin:
    # -100: arg_count() -> 0; -101/-103/-104/-105/-107/-108 -> 1; -102/-106 -> 2
    movl %edi, 16(%rsp)          # save sentinel
    movl $0, %eax
    cmpl $-100, %edi
    je .Ltce_bi_exp
    movl $2, %eax
    cmpl $-102, %edi
    je .Ltce_bi_exp
    cmpl $-106, %edi
    je .Ltce_bi_exp
    movl $1, %eax
.Ltce_bi_exp:
    movl %eax, 0(%rsp)           # expected argc
    movq AN_EXTRA(%r12), %rcx    # actual argc
    cmpl %eax, %ecx
    je .Ltce_bi_args
    movl $219, %edi              # E219: built-in arg count or type mismatch
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
.Ltce_bi_args:
    movl AN_C0(%r12), %eax
    movl %eax, 8(%rsp)
.Ltce_bi_loop:
    cmpl $-1, 8(%rsp)
    je .Ltce_bi_done
    movl $TYPE_I64, %esi
    cmpl $-108, 16(%rsp)
    jne .Ltce_bi_chk_t
    movl $TYPE_U8, %esi
.Ltce_bi_chk_t:
    movl 8(%rsp), %edi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltce_bi_next
    movl $TYPE_I64, %ecx
    cmpl $-108, 16(%rsp)
    jne .Ltce_bi_cmp_t
    movl $TYPE_U8, %ecx
.Ltce_bi_cmp_t:
    cmpl %ecx, %eax
    je .Ltce_bi_next
    movl 8(%rsp), %edi
    call tc_node_ptr
    movl $219, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
.Ltce_bi_next:
    movl 8(%rsp), %edi
    call tc_node_ptr
    movl AN_NEXT(%rax), %eax
    movl %eax, 8(%rsp)
    jmp .Ltce_bi_loop
.Ltce_bi_done:
    movl $TYPE_I64, %ebp
    cmpl $-108, 16(%rsp)
    jne .Ltce_call_store
    movl $TYPE_VOID, %ebp
    jmp .Ltce_call_ret_chk

.Ltce_call_argc:

    # Check arg count vs param count (E206)
    movl SY_SLOT(%r15), %eax     # expected param count
    movq AN_EXTRA(%r12), %rcx    # actual arg count
    cmpl %eax, %ecx
    je .Ltce_call_args
    movl $206, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error

.Ltce_call_args:
    movq 0(%rsp), %rax
    movl AN_C0(%rax), %r15d      # first NODE_PARAM
    movl AN_C0(%r12), %eax       # first arg expr
    movl %eax, 8(%rsp)
.Ltce_carg_loop:
    cmpl $-1, 8(%rsp)
    je .Ltce_call_ret_chk
    # Determine expected param type (if param exists)
    movl $TYPE_ERR, %esi
    cmpl $-1, %r15d
    je .Ltce_carg_chk
    movl %r15d, %edi
    call tc_node_ptr
    movl AN_TYPE(%rax), %esi
.Ltce_carg_chk:
    movl %esi, 16(%rsp)          # save expected param type
    movl 8(%rsp), %edi
    movl $1, %edx
    call tc_check_expr
    cmpl $TYPE_ERR, %eax
    je .Ltce_carg_next
    cmpl $TYPE_ERR, 16(%rsp)
    je .Ltce_carg_next
    cmpl 16(%rsp), %eax
    je .Ltce_carg_next
    # E207: argument type mismatch
    movl 8(%rsp), %edi
    call tc_node_ptr
    movl $207, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%rax), %edx
    movl AN_COL(%rax), %ecx
    movl AN_LEN(%rax), %r8d
    xorq %r9, %r9
    call diag_add_error
.Ltce_carg_next:
    movl 8(%rsp), %edi
    call tc_node_ptr
    movl AN_NEXT(%rax), %eax
    movl %eax, 8(%rsp)
    cmpl $-1, %r15d
    je .Ltce_carg_loop
    movl %r15d, %edi
    call tc_node_ptr
    movl AN_NEXT(%rax), %r15d
    jmp .Ltce_carg_loop

.Ltce_call_ret_chk:
    # Void call in expression value context -> E211!
    testl %r14d, %r14d
    jz .Ltce_call_store
    cmpl $TYPE_VOID, %ebp
    jne .Ltce_call_store
    movl $211, %edi
    movl $DIAG_TYPE, %esi
    movl AN_LINE(%r12), %edx
    movl AN_COL(%r12), %ecx
    movl AN_LEN(%r12), %r8d
    xorq %r9, %r9
    call diag_add_error
    jmp .Ltce_ret_err
.Ltce_call_store:
    movl %ebx, %edi
    movl %ebp, %esi
    xorl %edx, %edx
    xorl %ecx, %ecx
    xorq %r8, %r8
    call tc_write_type
    movl %ebp, %eax
    jmp .Ltce_done

.Ltce_ret_err:
    movl %ebx, %edi
    movl $TYPE_ERR, %esi
    xorl %edx, %edx
    xorl %ecx, %ecx
    xorq %r8, %r8
    call tc_write_type
    movl $TYPE_ERR, %eax

.Ltce_done:
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.Ltce_err_early:
    movl $TYPE_ERR, %eax
    ret

# ---------------------------------------------------------------------------
# Internal state & strings
# ---------------------------------------------------------------------------
.section .bss
.align 4
tc_cur_ret_type: .space 4

.section .rodata
tag_type_v1:   .asciz "TYPE_v1"
det_init_mis:  .asciz "initializer type does not match declaration"
det_is_const:  .asciz "declared as 'const'"
det_cond_bool: .asciz "expected 'bool'"
det_void_ret:  .asciz "function returns 'void'"
det_write_i64: .asciz "expected 'i64'"
det_u8_range:  .asciz "valid range is 0..255"
det_un_num:    .asciz "unary '-' or '~' requires i64 or u8"
det_un_bool:   .asciz "unary '!' requires bool"
det_bin_mis:   .asciz "incompatible operand types"

.section .note.GNU-stack,"",@progbits
