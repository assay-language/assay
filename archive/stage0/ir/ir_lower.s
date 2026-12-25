# Assay Stage-0: Stage 3 — IR LOWERING + --dump-ir Printer
# Matches docs/STAGE0.md §5-6.
# Reads: ast_buf, sym_buf, type_buf (never mutates AST or type_buf).
# Writes: func_buf, ir_buf, stage3_status (and updates sym.slot_id & sym.flags read-bit).
# Returns: 0 = PASS, 1 = E003 static table overflow.
#
# Operand conventions per opcode:
#   OP_FUNC_BEGIN: dst = func_id, src1 = frame_slots, src2 = frame_bytes, type = ret_type
#   OP_FUNC_END:   dst = func_id
#   OP_LABEL:      dst = label_id
#   OP_CONST:      dst = slot, imm = 64-bit value, type = TYPE_*
#   OP_COPY:       dst = slot, src1 = slot, type = TYPE_*
#   OP_ADD..OP_GE: dst = slot, src1 = slot, src2 = slot, type = result TYPE_*
#   OP_NEG/OP_NOT: dst = slot, src1 = slot, type = result TYPE_*
#   OP_JMP:        dst = label_id
#   OP_JZ:         dst = label_id, src1 = cond_slot, type = TYPE_BOOL
#   OP_ARG:        dst = arg_index (0..5), src1 = slot, type = arg TYPE_*
#   OP_CALL:       dst = slot (or -1 if void), src1 = callee_func_id, src2 = arg_count, type = ret TYPE_*
#   OP_RET:        src1 = slot (or -1 if void), type = ret TYPE_*
#   OP_WRITE:      src1 = slot, type = TYPE_I64
#   OP_ARR_INIT:   dst = base_slot, src1 = idx_slot, src2 = val_slot, imm = len, type = elem TYPE_*
#   OP_ARR_LOAD:   dst = slot, src1 = idx_slot, src2 = base_slot, imm = len, type = elem TYPE_*
#   OP_ARR_STORE:  dst = base_slot, src1 = idx_slot, src2 = val_slot, imm = len, type = elem TYPE_*
#   OP_SARR_LOAD:  dst = slot, src1 = idx_slot, src2 = sarr_id, imm = len, type = elem TYPE_*
#   OP_SARR_STORE: dst = sarr_id, src1 = idx_slot, src2 = val_slot, imm = len, type = elem TYPE_*

.section .text

.globl ir_lower_run, ir_dump

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
.equ FD_OUT,          1
.equ DIAG_SYS,        0
.equ STAGE_PASS,      1
.equ STAGE_FAIL,      2

.equ TYPE_VOID,       0
.equ TYPE_I64,        1
.equ TYPE_U8,         2
.equ TYPE_BOOL,       3

.equ AST_SIZE,        64
.equ SYM_SIZE,        64
.equ TYPE_ENTRY_SIZE, 32
.equ FUNC_CAP,        256
.equ FUNC_SIZE,       64
.equ IR_CAP,          131072
.equ IR_SIZE,         32
.equ MAX_LOOP_DEPTH,  32
.equ MAX_CALL_ARGS,   6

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
.equ NODE_BOOL,         21
.equ NODE_IDENT,        22
.equ NODE_UNARY,        23
.equ NODE_BINARY,       24
.equ NODE_CALL,         25
.equ NODE_INDEX,        26
.equ NODE_ARRAY_INIT,   27
.equ NODE_ARRAY_FILL,   28

# Token operator kinds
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
.equ SY_FUNC,         12
.equ SY_SLOT,         16
.equ SY_FLAGS,        20
.equ SY_NOFF,         24
.equ SY_NLEN,         28
.equ SY_ARRLEN,       48
.equ SYM_FLAG_READ,   1
.equ SYM_ARRAY,       5
.equ SYM_STATIC_ARRAY,6

# TypeEntry offsets (32 B)
.equ TE_TYPE,         0

# FuncEntry offsets (64 B)
.equ FN_SYM,          0
.equ FN_RET,          4
.equ FN_PARAM_CNT,    8
.equ FN_FRAME_SLOTS,  12
.equ FN_FRAME_BYTES,  16
.equ FN_IR_START,     20
.equ FN_IR_COUNT,     24
.equ FN_LABEL_COUNT,  28
.equ FN_NOFF,         32
.equ FN_NLEN,         36
.equ FN_PTYPES,       40

# IROp offsets (32 B)
.equ IR_OP,           0
.equ IR_TYPE,         4
.equ IR_DST,          8
.equ IR_SRC1,         12
.equ IR_SRC2,         16
.equ IR_LINE,         20
.equ IR_IMM,          24

# IR Opcodes (docs/STAGE0.md §6)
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

# ir_lower_run() -> eax = 0 (PASS), 1 (E003 overflow)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
ir_lower_run:
    pushq %rbx
    pushq %r12
    movl $0, func_count(%rip)
    movl $0, ir_count(%rip)
    movl $0, il_overflow(%rip)
    movl $0, il_loop_sp(%rip)

    movl ast_root(%rip), %edi
    cmpl $-1, %edi
    je .Lil_fail
    call il_node_ptr
    movl AN_C0(%rax), %ebx       # first NODE_FUNC

.Lil_fn_loop:
    cmpl $-1, %ebx
    je .Lil_done_ok
    cmpl $0, il_overflow(%rip)
    jne .Lil_fail
    movl %ebx, %edi
    call il_lower_func
    movl %ebx, %edi
    call il_node_ptr
    movl AN_NEXT(%rax), %ebx
    jmp .Lil_fn_loop

.Lil_done_ok:
    cmpl $0, il_overflow(%rip)
    jne .Lil_fail
    movl $STAGE_PASS, stage3_status(%rip)
    xorl %eax, %eax
    jmp .Lil_ret

.Lil_fail:
    movl $STAGE_FAIL, stage3_status(%rip)
    movl $1, %eax

.Lil_ret:
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

il_node_ptr:
    imull $AST_SIZE, %edi, %eax
    leaq ast_buf(%rip), %rcx
    addq %rcx, %rax
    ret

il_sym_ptr:
    imull $SYM_SIZE, %edi, %eax
    leaq sym_buf(%rip), %rcx
    addq %rcx, %rax
    ret

il_type_of:
    imull $TYPE_ENTRY_SIZE, %edi, %eax
    leaq type_buf(%rip), %rcx
    movl TE_TYPE(%rcx, %rax, 1), %eax
    ret

il_func_ptr:
    imull $FUNC_SIZE, %edi, %eax
    leaq func_buf(%rip), %rcx
    addq %rcx, %rax
    ret

il_new_slot:
    movl il_slot_cnt(%rip), %eax
    incl il_slot_cnt(%rip)
    ret

il_new_label:
    movl il_label_cnt(%rip), %eax
    incl il_label_cnt(%rip)
    ret

# il_emit(edi=op, esi=type, edx=dst, ecx=src1, r8d=src2, r9d=line, stack0=imm) -> eax=ir_idx (-1 ovf)
il_emit:
    movl ir_count(%rip), %eax
    cmpl $IR_CAP, %eax
    jae .Lie_ovf
    imull $IR_SIZE, %eax, %r10d
    leaq ir_buf(%rip), %r11
    addq %r10, %r11
    movl %edi, IR_OP(%r11)
    movl %esi, IR_TYPE(%r11)
    movl %edx, IR_DST(%r11)
    movl %ecx, IR_SRC1(%r11)
    movl %r8d, IR_SRC2(%r11)
    movl %r9d, IR_LINE(%r11)
    movq 8(%rsp), %r10           # 7th arg (imm) passed on stack right above return addr
    movq %r10, IR_IMM(%r11)
    incl ir_count(%rip)
    ret
.Lie_ovf:
    movl $1, il_overflow(%rip)
    movl $3, %edi
    xorl %esi, %esi
    xorl %edx, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    xorq %r9, %r9
    call diag_add_error
    movl $-1, %eax
    ret

# ---------------------------------------------------------------------------
# Function lowering
# ---------------------------------------------------------------------------

il_lower_func:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp               # 6 pushes (48) + 24 + ret (8) = 80 (16-aligned)

    movl %edi, %ebx              # NODE_FUNC idx
    call il_node_ptr
    movq %rax, %r12              # NODE_FUNC*

    movl func_count(%rip), %r13d # func_id
    cmpl $FUNC_CAP, %r13d
    jae .Llf_ovf
    incl func_count(%rip)

    movl %r13d, il_cur_func(%rip)
    movl $0, il_slot_cnt(%rip)
    movl $0, il_label_cnt(%rip)
    movl $0, il_loop_sp(%rip)

    # Initialize FuncEntry
    movl %r13d, %edi
    call il_func_ptr
    movq %rax, %r14              # FuncEntry*
    movq $0,  0(%r14); movq $0,  8(%r14)
    movq $0, 16(%r14); movq $0, 24(%r14)
    movq $0, 32(%r14); movq $0, 40(%r14)
    movq $0, 48(%r14); movq $0, 56(%r14)

    movl AN_VAL(%r12), %edi      # func sym_idx
    movl %edi, FN_SYM(%r14)
    call il_sym_ptr
    movl SY_NOFF(%rax), %ecx
    movl %ecx, FN_NOFF(%r14)
    movl SY_NLEN(%rax), %ecx
    movl %ecx, FN_NLEN(%r14)

    movl AN_TYPE(%r12), %ecx
    movl %ecx, FN_RET(%r14)
    movl %ecx, il_cur_ret(%rip)
    movl ir_count(%rip), %ecx
    movl %ecx, FN_IR_START(%r14)

    # Assign slots 0..param_count-1 to params and record param_types[]
    movl AN_C0(%r12), %r15d      # first NODE_PARAM
    xorl %ebp, %ebp              # param idx
.Llf_param:
    cmpl $-1, %r15d
    je .Llf_params_done
    movl %r15d, %edi
    call il_node_ptr
    movq %rax, 0(%rsp)           # NODE_PARAM*
    movl AN_TYPE(%rax), %ecx
    movl %ecx, FN_PTYPES(%r14, %rbp, 4)
    movl AN_VAL(%rax), %edi      # param sym_idx
    call il_sym_ptr
    movq %rax, 8(%rsp)
    call il_new_slot
    movq 8(%rsp), %rcx
    movl %eax, SY_SLOT(%rcx)
    incl %ebp
    movq 0(%rsp), %rax
    movl AN_NEXT(%rax), %r15d
    jmp .Llf_param

.Llf_params_done:
    movl %ebp, FN_PARAM_CNT(%r14)

    # Emit OP_FUNC_BEGIN (back-patch frame_slots & frame_bytes after body!)
    movl ir_count(%rip), %eax
    movl %eax, 16(%rsp)          # begin_ir_idx
    movl $OP_FUNC_BEGIN, %edi
    movl FN_RET(%r14), %esi
    movl %r13d, %edx             # dst = func_id
    xorl %ecx, %ecx              # src1 = frame_slots (patched later)
    xorl %r8d, %r8d              # src2 = frame_bytes (patched later)
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    # If lowering main(), emit static array initializers (skipping [0; N] already in .bss)
    cmpl main_func_id(%rip), %r13d
    jne .Llf_body
    call il_lower_static_arrays

.Llf_body:
    # Lower function body block
    movl AN_C1(%r12), %edi
    cmpl $-1, %edi
    je .Llf_implicit_ret
    call il_lower_block

.Llf_implicit_ret:
    # For void functions, guarantee a trailing OP_RET
    cmpl $TYPE_VOID, il_cur_ret(%rip)
    jne .Llf_emit_end
    movl ir_count(%rip), %eax
    testl %eax, %eax
    jz .Llf_add_vret
    decl %eax
    imull $IR_SIZE, %eax, %eax
    leaq ir_buf(%rip), %rcx
    cmpl $OP_RET, IR_OP(%rcx, %rax, 1)
    je .Llf_emit_end
.Llf_add_vret:
    movl $OP_RET, %edi
    movl $TYPE_VOID, %esi
    movl $-1, %edx
    movl $-1, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

.Llf_emit_end:
    movl $OP_FUNC_END, %edi
    movl FN_RET(%r14), %esi
    movl %r13d, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    # Finalize FuncEntry metrics (16-byte aligned frame!)
    movl il_slot_cnt(%rip), %eax
    movl %eax, FN_FRAME_SLOTS(%r14)
    imull $8, %eax, %ecx
    addl $15, %ecx
    andl $-16, %ecx
    movl %ecx, FN_FRAME_BYTES(%r14)
    movl ir_count(%rip), %edx
    subl FN_IR_START(%r14), %edx
    movl %edx, FN_IR_COUNT(%r14)
    movl il_label_cnt(%rip), %edx
    movl %edx, FN_LABEL_COUNT(%r14)

    # Back-patch OP_FUNC_BEGIN src1=frame_slots, src2=frame_bytes
    movl 16(%rsp), %edx
    cmpl $0, %edx
    jl .Llf_done
    imull $IR_SIZE, %edx, %edx
    leaq ir_buf(%rip), %rsi
    addq %rdx, %rsi
    movl %eax, IR_SRC1(%rsi)
    movl %ecx, IR_SRC2(%rsi)
    jmp .Llf_done

.Llf_ovf:
    movl $1, il_overflow(%rip)
    movl $3, %edi
    xorl %esi, %esi
    xorl %edx, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    xorq %r9, %r9
    call diag_add_error

.Llf_done:
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Block & statement lowering
# ---------------------------------------------------------------------------

il_lower_block:
    pushq %rbx
    call il_node_ptr
    movl AN_C0(%rax), %ebx
.Lilb_loop:
    cmpl $-1, %ebx
    je .Lilb_done
    cmpl $0, il_overflow(%rip)
    jne .Lilb_done
    movl %ebx, %edi
    call il_lower_stmt
    movl %ebx, %edi
    call il_node_ptr
    movl AN_NEXT(%rax), %ebx
    jmp .Lilb_loop
.Lilb_done:
    popq %rbx
    ret

il_lower_stmt:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp

    movl %edi, %ebx
    call il_node_ptr
    movq %rax, %r12
    movl AN_KIND(%r12), %ecx

    cmpl $NODE_VAR_DECL,     %ecx; je .Lls_vardecl
    cmpl $NODE_ASSIGN,       %ecx; je .Lls_assign
    cmpl $NODE_INDEX_ASSIGN, %ecx; je .Lls_idx_assign
    cmpl $NODE_IF,           %ecx; je .Lls_if
    cmpl $NODE_WHILE,        %ecx; je .Lls_while
    cmpl $NODE_BREAK,        %ecx; je .Lls_break
    cmpl $NODE_CONTINUE,     %ecx; je .Lls_continue
    cmpl $NODE_RETURN,       %ecx; je .Lls_return
    cmpl $NODE_WRITE,        %ecx; je .Lls_write
    cmpl $NODE_CALL_STMT,    %ecx; je .Lls_call_stmt
    cmpl $NODE_BLOCK,        %ecx; je .Lls_block
    jmp .Lls_done

.Lls_vardecl:
    cmpl $0, AN_EXTRA(%r12)
    jne .Lls_vd_array
    # Lower initializer expression first
    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %r13d             # init temp slot
    # Allocate slot for declared var/const
    call il_new_slot
    movl %eax, %r14d
    movl AN_VAL(%r12), %edi
    call il_sym_ptr
    movl %r14d, SY_SLOT(%rax)
    # Emit OP_COPY var_slot <- init_slot
    movl $OP_COPY, %edi
    movl AN_TYPE(%r12), %esi
    movl %r14d, %edx
    movl %r13d, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    jmp .Lls_done

.Lls_vd_array:
    # Reserve N contiguous 8-byte slots starting at base_slot
    movl il_slot_cnt(%rip), %r14d
    movl AN_EXTRA(%r12), %eax
    addl %eax, il_slot_cnt(%rip)
    movl AN_VAL(%r12), %edi
    call il_sym_ptr
    movl %r14d, SY_SLOT(%rax)
    # Call il_lower_arr_init(edi=op, esi=elem_type, edx=base_slot, ecx=init_node, r8d=arrlen, r9d=line)
    movl $OP_ARR_INIT, %edi
    movl AN_TYPE(%r12), %esi
    movl %r14d, %edx
    movl AN_C0(%r12), %ecx
    movl AN_EXTRA(%r12), %r8d
    movl AN_LINE(%r12), %r9d
    call il_lower_arr_init
    jmp .Lls_done

.Lls_assign:
    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %r13d
    movl AN_VAL(%r12), %edi
    call il_sym_ptr
    movl SY_SLOT(%rax), %r14d
    movl SY_TYPE(%rax), %esi
    movl $OP_COPY, %edi
    movl %r14d, %edx
    movl %r13d, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    jmp .Lls_done

.Lls_idx_assign:
    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %r13d             # idx_slot
    movl AN_C1(%r12), %edi
    call il_lower_expr
    movl %eax, %r14d             # val_slot
    movl AN_VAL(%r12), %edi
    call il_sym_ptr
    movl SY_KIND(%rax), %r15d
    movl SY_TYPE(%rax), %esi     # elem_type
    movl SY_SLOT(%rax), %edx     # base_slot or sarr_id
    movl SY_ARRLEN(%rax), %eax
    movq %rax, 0(%rsp)           # arrlen
    movl $OP_ARR_STORE, %edi
    cmpl $SYM_STATIC_ARRAY, %r15d
    jne .Lls_ia_emit
    movl $OP_SARR_STORE, %edi
.Lls_ia_emit:
    movl %r13d, %ecx             # src1 = idx_slot
    movl %r14d, %r8d             # src2 = val_slot
    movl AN_LINE(%r12), %r9d
    movq 0(%rsp), %rax           # imm = arrlen
    subq $16, %rsp
    movq %rax, 0(%rsp)
    call il_emit
    addq $16, %rsp
    jmp .Lls_done

.Lls_if:
    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %r13d             # cond slot
    call il_new_label
    movl %eax, %r14d             # L_else
    call il_new_label
    movl %eax, %r15d             # L_end

    # JZ cond, L_else (or L_end if no else branch)
    movl %r14d, %edx
    cmpl $-1, AN_C2(%r12)
    jne .Lls_if_jz
    movl %r15d, %edx
.Lls_if_jz:
    movl $OP_JZ, %edi
    movl $TYPE_BOOL, %esi
    movl %r13d, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    # then block
    movl AN_C1(%r12), %edi
    call il_lower_block

    cmpl $-1, AN_C2(%r12)
    je .Lls_if_end_lbl

    # JMP L_end
    movl $OP_JMP, %edi
    movl $TYPE_VOID, %esi
    movl %r15d, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    # L_else:
    movl $OP_LABEL, %edi
    movl $TYPE_VOID, %esi
    movl %r14d, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl AN_C2(%r12), %edi
    call il_lower_stmt

.Lls_if_end_lbl:
    movl $OP_LABEL, %edi
    movl $TYPE_VOID, %esi
    movl %r15d, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    jmp .Lls_done

.Lls_while:
    call il_new_label
    movl %eax, %r14d             # L_cond
    call il_new_label
    movl %eax, %r15d             # L_end

    # L_cond:
    movl $OP_LABEL, %edi
    movl $TYPE_VOID, %esi
    movl %r14d, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %r13d

    # JZ cond, L_end
    movl $OP_JZ, %edi
    movl $TYPE_BOOL, %esi
    movl %r15d, %edx
    movl %r13d, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    # Push loop targets
    movl il_loop_sp(%rip), %eax
    cmpl $MAX_LOOP_DEPTH, %eax
    jae .Lls_done
    leaq il_break_stk(%rip), %rcx
    movl %r15d, (%rcx, %rax, 4)
    leaq il_cont_stk(%rip), %rcx
    movl %r14d, (%rcx, %rax, 4)
    incl il_loop_sp(%rip)

    movl AN_C1(%r12), %edi
    call il_lower_block

    decl il_loop_sp(%rip)

    # JMP L_cond
    movl $OP_JMP, %edi
    movl $TYPE_VOID, %esi
    movl %r14d, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    # L_end:
    movl $OP_LABEL, %edi
    movl $TYPE_VOID, %esi
    movl %r15d, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    jmp .Lls_done

.Lls_break:
    movl il_loop_sp(%rip), %eax
    decl %eax
    leaq il_break_stk(%rip), %rcx
    movl (%rcx, %rax, 4), %edx
    movl $OP_JMP, %edi
    movl $TYPE_VOID, %esi
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    jmp .Lls_done

.Lls_continue:
    movl il_loop_sp(%rip), %eax
    decl %eax
    leaq il_cont_stk(%rip), %rcx
    movl (%rcx, %rax, 4), %edx
    movl $OP_JMP, %edi
    movl $TYPE_VOID, %esi
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    jmp .Lls_done

.Lls_return:
    cmpl $-1, AN_C0(%r12)
    je .Lls_ret_void
    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %ecx              # src1 = value slot
    movl $OP_RET, %edi
    movl il_cur_ret(%rip), %esi
    movl $-1, %edx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    jmp .Lls_done
.Lls_ret_void:
    movl $OP_RET, %edi
    movl $TYPE_VOID, %esi
    movl $-1, %edx
    movl $-1, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    jmp .Lls_done

.Lls_write:
    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %ecx
    movl $OP_WRITE, %edi
    movl $TYPE_I64, %esi
    movl $-1, %edx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    jmp .Lls_done

.Lls_call_stmt:
    movl AN_C0(%r12), %edi
    call il_lower_expr
    jmp .Lls_done

.Lls_block:
    movl %ebx, %edi
    call il_lower_block

.Lls_done:
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# il_lower_arr_init(edi=op, esi=elem_type, edx=base_or_id, ecx=init_node, r8d=arrlen, r9d=line)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
il_lower_arr_init:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $40, %rsp               # 6 pushes (48) + 40 + ret (8) = 96 (16-aligned)

    movl %edi, 0(%rsp)           # op (OP_ARR_INIT or OP_SARR_STORE)
    movl %esi, 4(%rsp)           # elem_type
    movl %edx, 8(%rsp)           # base_slot or sarr_id
    movl %r8d, 12(%rsp)          # arrlen
    movl %r9d, 16(%rsp)          # line
    movl %ecx, %ebx              # init_node idx
    cmpl $-1, %ebx
    je .Llai_done
    movl %ebx, %edi
    call il_node_ptr
    movq %rax, %r12
    cmpl $NODE_ARRAY_FILL, AN_KIND(%r12)
    je .Llai_fill

    # Element list: [e0, e1, ..., e_{N-1}]
    movl AN_C0(%r12), %r13d      # cur elem node idx
    xorl %r14d, %r14d            # cur elem index i = 0
.Llai_list_loop:
    cmpl $-1, %r13d
    je .Llai_done
    cmpl $0, il_overflow(%rip)
    jne .Llai_done
    movl %r13d, %edi
    call il_lower_expr
    movl %eax, %r15d             # val_slot
    call il_new_slot
    movl %eax, %ebp              # idx_slot
    movl $OP_CONST, %edi
    movl $TYPE_I64, %esi
    movl %ebp, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl 16(%rsp), %r9d
    movl %r14d, %eax
    subq $16, %rsp
    movq %rax, 0(%rsp)           # imm = i (zero-extended)
    call il_emit
    addq $16, %rsp

    movl 0(%rsp), %edi           # op
    movl 4(%rsp), %esi           # elem_type
    movl 8(%rsp), %edx           # base_slot or sarr_id
    movl %ebp, %ecx              # src1 = idx_slot
    movl %r15d, %r8d             # src2 = val_slot
    movl 16(%rsp), %r9d          # line
    movl 12(%rsp), %eax          # arrlen
    subq $16, %rsp
    movq %rax, 0(%rsp)           # imm = arrlen
    call il_emit
    addq $16, %rsp

    incl %r14d
    movl %r13d, %edi
    call il_node_ptr
    movl AN_NEXT(%rax), %r13d
    jmp .Llai_list_loop

.Llai_fill:
    # Fill loop: [val; N]
    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %r15d             # val_slot
    call il_new_slot
    movl %eax, 20(%rsp)          # idx_slot
    call il_new_slot
    movl %eax, 24(%rsp)          # len_slot
    call il_new_slot
    movl %eax, 28(%rsp)          # one_slot
    call il_new_slot
    movl %eax, %ebp              # cond_slot
    call il_new_label
    movl %eax, 32(%rsp)          # L_loop
    call il_new_label
    movl %eax, 36(%rsp)          # L_end

    # idx_slot <- 0
    movl $OP_CONST, %edi; movl $TYPE_I64, %esi; movl 20(%rsp), %edx
    xorl %ecx, %ecx; xorl %r8d, %r8d; movl 16(%rsp), %r9d
    subq $16, %rsp; movq $0, 0(%rsp); call il_emit; addq $16, %rsp
    # len_slot <- N
    movl $OP_CONST, %edi; movl $TYPE_I64, %esi; movl 24(%rsp), %edx
    xorl %ecx, %ecx; xorl %r8d, %r8d; movl 16(%rsp), %r9d
    movl 12(%rsp), %eax
    subq $16, %rsp; movq %rax, 0(%rsp); call il_emit; addq $16, %rsp
    # one_slot <- 1
    movl $OP_CONST, %edi; movl $TYPE_I64, %esi; movl 28(%rsp), %edx
    xorl %ecx, %ecx; xorl %r8d, %r8d; movl 16(%rsp), %r9d
    subq $16, %rsp; movq $1, 0(%rsp); call il_emit; addq $16, %rsp
    # L_loop:
    movl $OP_LABEL, %edi; movl $TYPE_VOID, %esi; movl 32(%rsp), %edx
    xorl %ecx, %ecx; xorl %r8d, %r8d; movl 16(%rsp), %r9d
    subq $16, %rsp; movq $0, 0(%rsp); call il_emit; addq $16, %rsp
    # cond_slot <- idx_slot < len_slot
    movl $OP_LT, %edi; movl $TYPE_BOOL, %esi; movl %ebp, %edx
    movl 20(%rsp), %ecx; movl 24(%rsp), %r8d; movl 16(%rsp), %r9d
    subq $16, %rsp; movq $0, 0(%rsp); call il_emit; addq $16, %rsp
    # JZ cond_slot -> L_end
    movl $OP_JZ, %edi; movl $TYPE_BOOL, %esi; movl 36(%rsp), %edx
    movl %ebp, %ecx; xorl %r8d, %r8d; movl 16(%rsp), %r9d
    subq $16, %rsp; movq $0, 0(%rsp); call il_emit; addq $16, %rsp
    # op dst=base_or_id, src1=idx_slot, src2=val_slot, imm=arrlen
    movl 0(%rsp), %edi; movl 4(%rsp), %esi; movl 8(%rsp), %edx
    movl 20(%rsp), %ecx; movl %r15d, %r8d; movl 16(%rsp), %r9d
    movl 12(%rsp), %eax
    subq $16, %rsp; movq %rax, 0(%rsp); call il_emit; addq $16, %rsp
    # idx_slot <- idx_slot + one_slot
    movl $OP_ADD, %edi; movl $TYPE_I64, %esi; movl 20(%rsp), %edx
    movl 20(%rsp), %ecx; movl 28(%rsp), %r8d; movl 16(%rsp), %r9d
    subq $16, %rsp; movq $0, 0(%rsp); call il_emit; addq $16, %rsp
    # JMP L_loop
    movl $OP_JMP, %edi; movl $TYPE_VOID, %esi; movl 32(%rsp), %edx
    xorl %ecx, %ecx; xorl %r8d, %r8d; movl 16(%rsp), %r9d
    subq $16, %rsp; movq $0, 0(%rsp); call il_emit; addq $16, %rsp
    # L_end:
    movl $OP_LABEL, %edi; movl $TYPE_VOID, %esi; movl 36(%rsp), %edx
    xorl %ecx, %ecx; xorl %r8d, %r8d; movl 16(%rsp), %r9d
    subq $16, %rsp; movq $0, 0(%rsp); call il_emit; addq $16, %rsp

.Llai_done:
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# il_lower_static_arrays() -> emits OP_SARR_STORE init for non-zero static arrays in main
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
il_lower_static_arrays:
    pushq %rbx
    pushq %r12
    pushq %r13
    movl ast_root(%rip), %edi
    cmpl $-1, %edi
    je .Llsa_done
    call il_node_ptr
    movl AN_C1(%rax), %ebx       # first NODE_STATIC_ARRAY
.Llsa_loop:
    cmpl $-1, %ebx
    je .Llsa_done
    cmpl $0, il_overflow(%rip)
    jne .Llsa_done
    movl %ebx, %edi
    call il_node_ptr
    movq %rax, %r12
    # Skip [0; N] — .bss is already zero-initialized by the OS!
    movl AN_C0(%r12), %edi
    cmpl $-1, %edi
    je .Llsa_next
    call il_node_ptr
    cmpl $NODE_ARRAY_FILL, AN_KIND(%rax)
    jne .Llsa_emit
    movl AN_C0(%rax), %edi
    call il_node_ptr
    movl AN_KIND(%rax), %ecx
    cmpl $NODE_INT, %ecx
    je .Llsa_chk0
    cmpl $NODE_BOOL, %ecx
    jne .Llsa_emit
.Llsa_chk0:
    cmpq $0, AN_VAL(%rax)
    je .Llsa_next
.Llsa_emit:
    movl AN_VAL(%r12), %edi
    call il_sym_ptr
    movl SY_SLOT(%rax), %edx     # sarr_id
    movl $OP_SARR_STORE, %edi
    movl AN_TYPE(%r12), %esi     # elem_type
    movl AN_C0(%r12), %ecx       # init_node
    movl AN_EXTRA(%r12), %r8d    # arrlen
    movl AN_LINE(%r12), %r9d     # line
    call il_lower_arr_init
.Llsa_next:
    movl AN_NEXT(%r12), %ebx
    jmp .Llsa_loop
.Llsa_done:
    popq %r13
    popq %r12
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# Expression lowering -> eax = result slot id (or -1 for void call stmt)
# ---------------------------------------------------------------------------
il_lower_expr:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $88, %rsp               # locals (arg_slots[6], arg_types[6], etc.), 16-aligned

    movl %edi, %ebx
    call il_node_ptr
    movq %rax, %r12
    movl %ebx, %edi
    call il_type_of
    movl %eax, %ebp              # expr resolved type
    movl AN_KIND(%r12), %ecx

    cmpl $NODE_INT,    %ecx; je .Lle_const
    cmpl $NODE_BOOL,   %ecx; je .Lle_const
    cmpl $NODE_IDENT,  %ecx; je .Lle_ident
    cmpl $NODE_UNARY,  %ecx; je .Lle_unary
    cmpl $NODE_BINARY, %ecx; je .Lle_binary
    cmpl $NODE_CALL,   %ecx; je .Lle_call
    cmpl $NODE_INDEX,  %ecx; je .Lle_index
    movl $-1, %eax
    jmp .Lle_done

.Lle_const:
    call il_new_slot
    movl %eax, %r13d
    movl $OP_CONST, %edi
    movl %ebp, %esi
    movl %r13d, %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    movq AN_VAL(%r12), %rax
    subq $16, %rsp
    movq %rax, 0(%rsp)
    call il_emit
    addq $16, %rsp
    movl %r13d, %eax
    jmp .Lle_done

.Lle_ident:
    movl AN_VAL(%r12), %edi
    call il_sym_ptr
    # Mark symbol as READ (used by memory_checker for W301 & used_bytes!)
    orl $SYM_FLAG_READ, SY_FLAGS(%rax)
    movl SY_SLOT(%rax), %eax
    jmp .Lle_done

.Lle_index:
    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %r13d             # idx_slot
    movl AN_VAL(%r12), %edi
    call il_sym_ptr
    orl $SYM_FLAG_READ, SY_FLAGS(%rax)
    movl SY_KIND(%rax), %r14d
    movl SY_TYPE(%rax), %ebp     # elem_type
    movl SY_SLOT(%rax), %r15d    # base_slot or sarr_id
    movl SY_ARRLEN(%rax), %eax
    movq %rax, 0(%rsp)           # arrlen (zero-extended to 64-bit)
    call il_new_slot
    movl %eax, 8(%rsp)           # dst_slot
    movl $OP_ARR_LOAD, %edi
    cmpl $SYM_STATIC_ARRAY, %r14d
    jne .Lle_idx_emit
    movl $OP_SARR_LOAD, %edi
.Lle_idx_emit:
    movl %ebp, %esi
    movl 8(%rsp), %edx           # dst_slot
    movl %r13d, %ecx             # src1 = idx_slot
    movl %r15d, %r8d             # src2 = base_slot or sarr_id
    movl AN_LINE(%r12), %r9d
    movq 0(%rsp), %rax           # imm = arrlen
    subq $16, %rsp
    movq %rax, 0(%rsp)
    call il_emit
    addq $16, %rsp
    movl 8(%rsp), %eax
    jmp .Lle_done

.Lle_unary:
    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %r13d
    call il_new_slot
    movl %eax, %r14d
    movl $OP_NEG, %edi
    cmpl $TOK_NOT, AN_FLAGS(%r12)
    je .Lle_un_not
    cmpl $TOK_BIT_NOT, AN_FLAGS(%r12)
    je .Lle_un_bnot
    jmp .Lle_un_emit
.Lle_un_not:
    movl $OP_NOT, %edi
    jmp .Lle_un_emit
.Lle_un_bnot:
    movl $OP_BNOT, %edi
.Lle_un_emit:
    movl %ebp, %esi
    movl %r14d, %edx
    movl %r13d, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    movl %r14d, %eax
    jmp .Lle_done

.Lle_binary:
    movl AN_FLAGS(%r12), %r15d
    cmpl $TOK_AND, %r15d; je .Lle_and
    cmpl $TOK_OR,  %r15d; je .Lle_or

    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %r13d             # lhs slot
    movl AN_C1(%r12), %edi
    call il_lower_expr
    movl %eax, %r14d             # rhs slot
    call il_new_slot
    movl %eax, 0(%rsp)           # dst slot

    movl $OP_ADD, %edi
    cmpl $TOK_PLUS,    %r15d; je .Lle_bin_go
    movl $OP_SUB, %edi
    cmpl $TOK_MINUS,   %r15d; je .Lle_bin_go
    movl $OP_MUL, %edi
    cmpl $TOK_STAR,    %r15d; je .Lle_bin_go
    movl $OP_DIV, %edi
    cmpl $TOK_SLASH,   %r15d; je .Lle_bin_go
    movl $OP_MOD, %edi
    cmpl $TOK_PERCENT, %r15d; je .Lle_bin_go
    movl $OP_EQ, %edi
    cmpl $TOK_EQ,      %r15d; je .Lle_bin_go
    movl $OP_NE, %edi
    cmpl $TOK_NE,      %r15d; je .Lle_bin_go
    movl $OP_LT, %edi
    cmpl $TOK_LT,      %r15d; je .Lle_bin_go
    movl $OP_LE, %edi
    cmpl $TOK_LE,      %r15d; je .Lle_bin_go
    movl $OP_GT, %edi
    cmpl $TOK_GT,      %r15d; je .Lle_bin_go
    movl $OP_GE, %edi
    cmpl $TOK_GE,      %r15d; je .Lle_bin_go
    movl $OP_BAND, %edi
    cmpl $TOK_BIT_AND, %r15d; je .Lle_bin_go
    movl $OP_BOR, %edi
    cmpl $TOK_BIT_OR,  %r15d; je .Lle_bin_go
    movl $OP_BXOR, %edi
    cmpl $TOK_BIT_XOR, %r15d; je .Lle_bin_go
    movl $OP_SHL, %edi
    cmpl $TOK_SHL,     %r15d; je .Lle_bin_go
    movl $OP_SHR, %edi
.Lle_bin_go:
    movl %ebp, %esi
    movl 0(%rsp), %edx
    movl %r13d, %ecx
    movl %r14d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    movl 0(%rsp), %eax
    jmp .Lle_done

# Short-circuit &&
.Lle_and:
    call il_new_slot
    movl %eax, 0(%rsp)           # res slot
    call il_new_label
    movl %eax, 4(%rsp)           # L_false
    call il_new_label
    movl %eax, 8(%rsp)           # L_end

    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %ecx
    movl $OP_JZ, %edi
    movl $TYPE_BOOL, %esi
    movl 4(%rsp), %edx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl AN_C1(%r12), %edi
    call il_lower_expr
    movl %eax, %ecx
    movl $OP_COPY, %edi
    movl $TYPE_BOOL, %esi
    movl 0(%rsp), %edx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl $OP_JMP, %edi
    movl $TYPE_VOID, %esi
    movl 8(%rsp), %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl $OP_LABEL, %edi
    movl $TYPE_VOID, %esi
    movl 4(%rsp), %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl $OP_CONST, %edi
    movl $TYPE_BOOL, %esi
    movl 0(%rsp), %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl $OP_LABEL, %edi
    movl $TYPE_VOID, %esi
    movl 8(%rsp), %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    movl 0(%rsp), %eax
    jmp .Lle_done

# Short-circuit ||
.Lle_or:
    call il_new_slot
    movl %eax, 0(%rsp)           # res slot
    call il_new_label
    movl %eax, 4(%rsp)           # L_rhs
    call il_new_label
    movl %eax, 8(%rsp)           # L_end

    movl AN_C0(%r12), %edi
    call il_lower_expr
    movl %eax, %ecx
    movl $OP_JZ, %edi
    movl $TYPE_BOOL, %esi
    movl 4(%rsp), %edx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl $OP_CONST, %edi
    movl $TYPE_BOOL, %esi
    movl 0(%rsp), %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $1, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl $OP_JMP, %edi
    movl $TYPE_VOID, %esi
    movl 8(%rsp), %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl $OP_LABEL, %edi
    movl $TYPE_VOID, %esi
    movl 4(%rsp), %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl AN_C1(%r12), %edi
    call il_lower_expr
    movl %eax, %ecx
    movl $OP_COPY, %edi
    movl $TYPE_BOOL, %esi
    movl 0(%rsp), %edx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp

    movl $OP_LABEL, %edi
    movl $TYPE_VOID, %esi
    movl 8(%rsp), %edx
    xorl %ecx, %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    movl 0(%rsp), %eax
    jmp .Lle_done

# Call: evaluate all args into temp slots first, THEN emit OP_ARG + OP_CALL
.Lle_call:
    movl AN_VAL(%r12), %edi
    cmpl $-100, %edi
    jle .Lle_builtin
    call il_sym_ptr
    movl SY_FUNC(%rax), %r15d    # callee func_id
    jmp .Lle_call_args_start

.Lle_builtin:
    movl %edi, %r15d             # sentinel (-100..-102)
    xorl %r14d, %r14d
    movl AN_C0(%r12), %r13d
.Lle_bi_eval:
    cmpl $-1, %r13d
    je .Lle_bi_emit
    cmpl $MAX_CALL_ARGS, %r14d
    jae .Lle_bi_emit
    movl %r13d, %edi
    call il_lower_expr
    movl %eax, 16(%rsp, %r14, 4)
    incl %r14d
    movl %r13d, %edi
    call il_node_ptr
    movl AN_NEXT(%rax), %r13d
    jmp .Lle_bi_eval
.Lle_bi_emit:
    call il_new_slot
    movl %eax, 0(%rsp)           # dst slot
    movl %eax, %edx
    xorl %ecx, %ecx              # src1
    xorl %r8d, %r8d              # src2
    movl $OP_ARG_COUNT, %edi
    cmpl $-100, %r15d
    je .Lle_bi_go
    movl 16(%rsp), %ecx
    movl $OP_ARG_LEN, %edi
    cmpl $-101, %r15d
    je .Lle_bi_go
    movl $OP_FILE_OPEN_R, %edi
    cmpl $-103, %r15d
    je .Lle_bi_go
    movl $OP_FILE_OPEN_W, %edi
    cmpl $-104, %r15d
    je .Lle_bi_go
    movl $OP_FILE_READ, %edi
    cmpl $-105, %r15d
    je .Lle_bi_go
    movl $OP_FILE_CLOSE, %edi
    cmpl $-107, %r15d
    je .Lle_bi_go
    movl 20(%rsp), %r8d
    movl $OP_ARG_BYTE, %edi
    cmpl $-102, %r15d
    je .Lle_bi_go
    movl $OP_FILE_WRITE, %edi
    cmpl $-106, %r15d
    je .Lle_bi_go
    # OP_WRITE_BYTE (-108): void, src1 = u8 byte slot, dst = -1
    movl $OP_WRITE_BYTE, %edi
    movl $TYPE_U8, %esi
    movl $-1, %edx
    movl 16(%rsp), %ecx
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    movl $-1, %eax
    jmp .Lle_done
.Lle_bi_go:
    movl $TYPE_I64, %esi
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    movl 0(%rsp), %eax
    jmp .Lle_done

.Lle_call_args_start:

    # arg_slots[6] at 16(%rsp), arg_types[6] at 40(%rsp)
    xorl %r14d, %r14d            # arg count
    movl AN_C0(%r12), %r13d      # first arg ASTNode idx
.Lle_eval_arg:
    cmpl $-1, %r13d
    je .Lle_emit_args
    cmpl $MAX_CALL_ARGS, %r14d
    jae .Lle_emit_args
    movl %r13d, %edi
    call il_type_of
    movl %eax, 40(%rsp, %r14, 4)
    movl %r13d, %edi
    call il_lower_expr
    movl %eax, 16(%rsp, %r14, 4)
    incl %r14d
    movl %r13d, %edi
    call il_node_ptr
    movl AN_NEXT(%rax), %r13d
    jmp .Lle_eval_arg

.Lle_emit_args:
    xorl %r13d, %r13d
.Lle_ea_loop:
    cmpl %r14d, %r13d
    jae .Lle_emit_call
    movl $OP_ARG, %edi
    movl 40(%rsp, %r13, 4), %esi
    movl %r13d, %edx             # arg_index
    movl 16(%rsp, %r13, 4), %ecx # arg slot
    xorl %r8d, %r8d
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    incl %r13d
    jmp .Lle_ea_loop

.Lle_emit_call:
    movl $-1, %edx               # dst = -1 for void
    cmpl $TYPE_VOID, %ebp
    je .Lle_call_go
    call il_new_slot
    movl %eax, %edx
.Lle_call_go:
    movl %edx, 0(%rsp)           # save result slot
    movl $OP_CALL, %edi
    movl %ebp, %esi
    movl %r15d, %ecx             # src1 = callee_func_id
    movl %r14d, %r8d             # src2 = arg_count
    movl AN_LINE(%r12), %r9d
    subq $16, %rsp
    movq $0, 0(%rsp)
    call il_emit
    addq $16, %rsp
    movl 0(%rsp), %eax

.Lle_done:
    addq $88, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# ---------------------------------------------------------------------------
# --dump-ir human-readable flat IR printer
# ---------------------------------------------------------------------------

# ir_dump() -> prints all IR instructions to stdout (FD_OUT)
# preserves: rbx, rbp, r12-r15 | clobbers: rax, rcx, rdx, rsi, rdi, r8-r11
ir_dump:
    pushq %rbx
    pushq %r12
    pushq %r13
    movl $FD_OUT, %edi
    leaq dump_hdr(%rip), %rsi
    call io_write_str

    xorl %ebx, %ebx
    movl ir_count(%rip), %r12d
.Lid_loop:
    cmpl %r12d, %ebx
    jae .Lid_done
    imull $IR_SIZE, %ebx, %eax
    leaq ir_buf(%rip), %r13
    addq %rax, %r13

    movl $FD_OUT, %edi
    movl %ebx, %esi
    movl $4, %edx
    call io_write_u64_pad
    movl $FD_OUT, %edi
    leaq dump_sep(%rip), %rsi
    call io_write_str

    movl IR_OP(%r13), %edi
    call .Lid_op_name
    movl $FD_OUT, %edi
    movq %rax, %rsi
    call io_write_str
    movl $FD_OUT, %edi
    leaq dump_sp(%rip), %rsi
    call io_write_str

    movl IR_OP(%r13), %eax
    cmpl $OP_LABEL, %eax;      je .Lid_lbl
    cmpl $OP_JMP, %eax;        je .Lid_lbl
    cmpl $OP_JZ, %eax;         je .Lid_jz
    cmpl $OP_CONST, %eax;      je .Lid_const
    cmpl $OP_FUNC_BEGIN, %eax; je .Lid_fn
    cmpl $OP_FUNC_END, %eax;   je .Lid_fend
    cmpl $OP_CALL, %eax;       je .Lid_call
    cmpl $OP_ARG, %eax;        je .Lid_arg
    cmpl $OP_RET, %eax;        je .Lid_ret
    cmpl $OP_WRITE, %eax;      je .Lid_ret
    cmpl $OP_COPY, %eax;       je .Lid_un
    cmpl $OP_NEG, %eax;        je .Lid_un
    cmpl $OP_NOT, %eax;        je .Lid_un
    cmpl $OP_BNOT, %eax;       je .Lid_un
    cmpl $OP_ARR_LOAD, %eax;   je .Lid_arr_ld
    cmpl $OP_ARR_INIT, %eax;   je .Lid_arr_st
    cmpl $OP_ARR_STORE, %eax;  je .Lid_arr_st
    cmpl $OP_SARR_LOAD, %eax;  je .Lid_sarr_ld
    cmpl $OP_SARR_STORE, %eax; je .Lid_sarr_st
    cmpl $OP_ARG_COUNT, %eax;   je .Lid_dst_only
    cmpl $OP_ARG_LEN, %eax;     je .Lid_un
    cmpl $OP_FILE_OPEN_R, %eax; je .Lid_un
    cmpl $OP_FILE_OPEN_W, %eax; je .Lid_un
    cmpl $OP_FILE_READ, %eax;   je .Lid_un
    cmpl $OP_FILE_CLOSE, %eax;  je .Lid_un
    cmpl $OP_WRITE_BYTE, %eax;  je .Lid_ret
    # Binary: tDST = tSRC1, tSRC2
    movl $FD_OUT, %edi; movl $'t', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_eq(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_cm(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC2(%r13), %esi; call io_write_u64
    jmp .Lid_nl
.Lid_dst_only:
    movl $FD_OUT, %edi; movl $'t', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    jmp .Lid_nl
.Lid_arr_ld:
    movl $FD_OUT, %edi; movl $'t', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_eq(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC2(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_lb_t(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; movl $']', %esi; call io_write_char
    jmp .Lid_nl
.Lid_arr_st:
    movl $FD_OUT, %edi; movl $'t', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_lb_t(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_rb_eq(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC2(%r13), %esi; call io_write_u64
    jmp .Lid_nl
.Lid_sarr_ld:
    movl $FD_OUT, %edi; movl $'t', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_eq_s(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC2(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_lb_t(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; movl $']', %esi; call io_write_char
    jmp .Lid_nl
.Lid_sarr_st:
    movl $FD_OUT, %edi; leaq dump_sid(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_lb_t(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_rb_eq(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC2(%r13), %esi; call io_write_u64
    jmp .Lid_nl
.Lid_un:
    movl $FD_OUT, %edi; movl $'t', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_eq(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
    jmp .Lid_nl
.Lid_const:
    movl $FD_OUT, %edi; movl $'t', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_ceq(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movq IR_IMM(%r13), %rsi; call io_write_i64
    jmp .Lid_nl
.Lid_lbl:
    movl $FD_OUT, %edi; movl $'L', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    jmp .Lid_nl
.Lid_jz:
    movl $FD_OUT, %edi; movl $'t', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_to_l(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    jmp .Lid_nl
.Lid_fn:
    movl $FD_OUT, %edi; leaq dump_fid(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_sl(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_fr(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC2(%r13), %esi; call io_write_u64
    jmp .Lid_nl
.Lid_fend:
    movl $FD_OUT, %edi; leaq dump_fid(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    jmp .Lid_nl
.Lid_call:
    movl $FD_OUT, %edi; leaq dump_fid(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_argc(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC2(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_dst(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movslq IR_DST(%r13), %rsi; call io_write_i64
    jmp .Lid_nl
.Lid_arg:
    movl $FD_OUT, %edi; movl $'#', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_DST(%r13), %esi; call io_write_u64
    movl $FD_OUT, %edi; leaq dump_eq(%rip), %rsi; call io_write_str
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
    jmp .Lid_nl
.Lid_ret:
    cmpl $0, IR_SRC1(%r13)
    jl .Lid_nl
    movl $FD_OUT, %edi; movl $'t', %esi; call io_write_char
    movl $FD_OUT, %edi; movl IR_SRC1(%r13), %esi; call io_write_u64
.Lid_nl:
    movl $FD_OUT, %edi
    movl $'\n', %esi
    call io_write_char
    incl %ebx
    jmp .Lid_loop
.Lid_done:
    popq %r13
    popq %r12
    popq %rbx
    ret

.Lid_op_name:
    cmpl $1,  %edi; jl .Lon_bad
    cmpl $44, %edi; ja .Lon_bad
    decl %edi
    leaq op_names(%rip), %rax
    movq (%rax, %rdi, 8), %rax
    ret
.Lon_bad:
    leaq on_bad(%rip), %rax
    ret

# ---------------------------------------------------------------------------
# Internal state & strings
# ---------------------------------------------------------------------------
.section .bss
.align 4
il_overflow:  .space 4
il_cur_func:  .space 4
il_cur_ret:   .space 4
il_slot_cnt:  .space 4
il_label_cnt: .space 4
il_loop_sp:   .space 4
.align 4
il_break_stk: .space MAX_LOOP_DEPTH * 4
il_cont_stk:  .space MAX_LOOP_DEPTH * 4

.section .rodata
dump_hdr:   .asciz "\n--- ASSAY FLAT IR ---\n"
dump_sep:   .asciz " | "
dump_sp:    .asciz " "
dump_eq:    .asciz " <- t"
dump_eq_s:  .asciz " <- S#"
dump_sid:   .asciz "S#"
dump_lb_t:  .asciz "[t"
dump_rb_eq: .asciz "] <- t"
dump_ceq:   .asciz " <- "
dump_cm:    .asciz ", t"
dump_to_l:  .asciz " -> L"
dump_fid:   .asciz "fn#"
dump_sl:    .asciz " slots="
dump_fr:    .asciz " frame="
dump_argc:  .asciz " argc="
dump_dst:   .asciz " -> slot="

on_01: .asciz "FUNC_BEGIN"
on_02: .asciz "FUNC_END  "
on_03: .asciz "LABEL     "
on_04: .asciz "CONST     "
on_05: .asciz "COPY      "
on_06: .asciz "ADD       "
on_07: .asciz "SUB       "
on_08: .asciz "MUL       "
on_09: .asciz "DIV       "
on_10: .asciz "MOD       "
on_11: .asciz "NEG       "
on_12: .asciz "EQ        "
on_13: .asciz "NE        "
on_14: .asciz "LT        "
on_15: .asciz "LE        "
on_16: .asciz "GT        "
on_17: .asciz "GE        "
on_18: .asciz "NOT       "
on_19: .asciz "JMP       "
on_20: .asciz "JZ        "
on_21: .asciz "ARG       "
on_22: .asciz "CALL      "
on_23: .asciz "RET       "
on_24: .asciz "WRITE     "
on_25: .asciz "BAND      "
on_26: .asciz "BOR       "
on_27: .asciz "BXOR      "
on_28: .asciz "BNOT      "
on_29: .asciz "SHL       "
on_30: .asciz "SHR       "
on_31: .asciz "ARR_INIT  "
on_32: .asciz "ARR_LOAD  "
on_33: .asciz "ARR_STORE "
on_34: .asciz "SARR_LOAD "
on_35: .asciz "SARR_STORE"
on_36: .asciz "ARG_COUNT "
on_37: .asciz "ARG_LEN   "
on_38: .asciz "ARG_BYTE  "
on_39: .asciz "FILE_OPENR"
on_40: .asciz "FILE_OPENW"
on_41: .asciz "FILE_READ "
on_42: .asciz "FILE_WRITE"
on_43: .asciz "FILE_CLOSE"
on_44: .asciz "WRITE_BYTE"
on_bad:.asciz "INVALID   "

.align 8
op_names:
    .quad on_01, on_02, on_03, on_04, on_05, on_06, on_07, on_08
    .quad on_09, on_10, on_11, on_12, on_13, on_14, on_15, on_16
    .quad on_17, on_18, on_19, on_20, on_21, on_22, on_23, on_24
    .quad on_25, on_26, on_27, on_28, on_29, on_30, on_31, on_32
    .quad on_33, on_34, on_35, on_36, on_37, on_38, on_39, on_40
    .quad on_41, on_42, on_43, on_44

.section .note.GNU-stack,"",@progbits
