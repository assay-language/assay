# Assay Stage-0 Compiler Internals (`stage0/`)

**Language:** Linux `x86_64` AT&T Assembly (GNU `as` + `ld`)  
**Runtime:** Zero `libc`, zero `malloc`, direct Linux syscalls only.

---

## 1. Module Map & One-Way Data Flow

| File | Responsibility | Writes |
| :--- | :--- | :--- |
| `stage0/main.s` | `_start`, CLI parsing, reads input file, runs stages 1–6 in order, writes `.s` only on `APPROVED` | `in_path`, `out_path`, CLI flags |
| `stage0/core/io.s` | Raw Linux syscall wrappers, string/decimal/hex output helpers | — |
| `stage0/core/memory.s` | Static `.bss` buffers, counters, and shared global state (`id1..id3`, `verdict_ok`) | `.bss` arenas |
| `stage0/core/hash.s` | 64-bit chained FNV-1a digest routines | hash accumulator |
| `stage0/core/diagnostics.s` | Error/warning catalog (`E0xx`–`E4xx`, `W3xx`), optional `hint:`, ANSI box renderer, Memory Report table, Final Verdict Box | `err_buf`, `warn_buf` |
| `stage0/frontend/code_checker.s` | Lexer, parser, scopes, loop/return/main checks | `tokens_buf`, `ast_buf`, `sym_buf`, `id1` |
| `stage0/checkers/type_checker.s` | Exact type & `const` checking, `u8` bounds, `write(i64)` check | `type_buf`, `id2` |
| `stage0/ir/ir_lower.s` | Flattens AST + types to 32-byte `IROp` records, assigns slots & labels | `func_buf`, `ir_buf` |
| `stage0/checkers/memory_checker.s` | Byte accounting, `W301` unused vars, const div/mod `0`, call matrix recursion check, frame cap | `mem_report_buf`, `id3` |
| `stage0/checkers/verdict_checker.s` | Recomputes `ID₁→ID₂→ID₃`, independent IR invariant audit, `--test-tamper-ir` | `verdict_ok` |
| `stage0/backend/codegen_x64.s` | Mechanical IR → AT&T `x86_64` `.s` emitter (refuses if `verdict_ok != 1`) | `out_asm_buf` |

---

## 2. Register & ABI Convention

All internal routines follow the **System V AMD64 ABI** so they stay uniform and `gdb`-friendly:
- **Arguments:** `%rdi`, `%rsi`, `%rdx`, `%rcx`, `%r8`, `%r9`
- **Return value:** `%rax` (secondary in `%rdx` when needed)
- **Callee-saved (must preserve):** `%rbx`, `%rbp`, `%r12`, `%r13`, `%r14`, `%r15`
- **Caller-saved (scratch):** `%rax`, `%rcx`, `%rdx`, `%rsi`, `%rdi`, `%r8`–`%r11`
- **Stack alignment:** `%rsp` is 16-byte aligned before every `call`.

**Mandatory 2-line contract above every function:**
```asm
# hash_bytes(rdi = ptr, rsi = len, rdx = prev_hash) -> rax = new_hash
# preserves: rbx, rbp, r12-r15 | clobbers: rcx, rdx, rsi, rdi, r8-r11
```

### Linux `x86_64` Syscalls Used
| Syscall | `%rax` | Args |
| :--- | ---: | :--- |
| `sys_read` | `0` | `rdi=fd, rsi=buf, rdx=len` |
| `sys_write` | `1` | `rdi=fd, rsi=buf, rdx=len` |
| `sys_open` | `2` | `rdi=path, rsi=flags, rdx=mode` |
| `sys_close` | `3` | `rdi=fd` |
| `sys_exit` | `60` | `rdi=code` |

*(Linux clobbers `%rcx` and `%r11` on `syscall`.)*

---

## 3. Type & Flag Constants (`.equ`)

```asm
.equ TYPE_VOID, 0
.equ TYPE_I64,  1
.equ TYPE_U8,   2
.equ TYPE_BOOL, 3

.equ MAX_PARAMS,      6
.equ MAX_FRAME_BYTES, 65536
.equ MAX_ERRORS,      16
.equ MAX_WARNINGS,    16
```

---

## 4. Static `.bss` Buffer Sizes (`stage0/core/memory.s`)

| Buffer | Capacity | Entry Size | Total Size |
| :--- | ---: | ---: | ---: |
| `source_buf` | 65,536 | 1 B | 64 KB |
| `tokens_buf` | 4,096 | 32 B | 128 KB |
| `ast_buf` | 4,096 | 64 B | 256 KB |
| `sym_buf` | 512 | 64 B | 32 KB |
| `type_buf` | 4,096 | 32 B | 128 KB |
| `func_buf` | 64 | 64 B | 4 KB |
| `ir_buf` | 8,192 | 32 B | 256 KB |
| `mem_report_buf` | 64 | 64 B | 4 KB |
| `call_matrix` | 64 × 64 | 1 B | 4 KB |
| `err_buf` | 16 | 64 B | 1 KB |
| `warn_buf` | 16 | 64 B | 1 KB |
| `out_asm_buf` | 262,144 | 1 B | 256 KB |

---

## 5. Exact Record Byte Layouts

### `Token` — 32 bytes
| Offset | Size | Field |
| ---: | ---: | :--- |
| `0` | 4 | `kind` (`TOK_*`) |
| `4` | 4 | `line` (1-based) |
| `8` | 4 | `col` (1-based) |
| `12` | 4 | `len` (byte length of token span) |
| `16` | 8 | `start` (byte offset into `source_buf`) |
| `24` | 8 | `int_val` (parsed value for `TOK_INT` / `TOK_BOOL`) |

### `ASTNode` — 64 bytes
| Offset | Size | Field |
| ---: | ---: | :--- |
| `0` | 4 | `kind` (`NODE_*`) |
| `4` | 4 | `flags` (`is_const`, `op_kind`, etc.) |
| `8` | 4 | `line` |
| `12` | 4 | `col` |
| `16` | 4 | `len` |
| `20` | 4 | `type_id` (declared type or resolved later) |
| `24` | 8 | `val_or_sym` (int literal value or `sym_buf` index / name offset) |
| `32` | 4 | `c0` (child 0 AST index, or `-1`) |
| `36` | 4 | `c1` (child 1 AST index, or `-1`) |
| `40` | 4 | `c2` (child 2 AST index, or `-1`) |
| `44` | 4 | `c3` (child 3 AST index, or `-1`) |
| `48` | 4 | `next` (sibling list index, or `-1`) |
| `52` | 4 | `reserved` (`0`) |
| `56` | 8 | `extra` (function/block metadata) |

### `Symbol` — 64 bytes
| Offset | Size | Field |
| ---: | ---: | :--- |
| `0` | 4 | `kind` (`SYM_VAR=1`, `SYM_CONST=2`, `SYM_PARAM=3`, `SYM_FUNC=4`) |
| `4` | 4 | `type_id` |
| `8` | 4 | `scope_depth` |
| `12` | 4 | `func_id` |
| `16` | 4 | `slot_id` (local stack slot index, or param count for `SYM_FUNC`) |
| `20` | 4 | `flags` (`used`, `assigned`) |
| `24` | 4 | `name_off` (offset into `source_buf`) |
| `28` | 4 | `name_len` |
| `32` | 4 | `decl_line` |
| `36` | 4 | `decl_col` |
| `40` | 4 | `decl_len` |
| `44` | 4 | `ast_idx` |
| `48` | 16 | `reserved` (`0`) |

### `TypeEntry` — 32 bytes (1-to-1 with `ast_buf` index)
| Offset | Size | Field |
| ---: | ---: | :--- |
| `0` | 4 | `type_id` (`TYPE_*`) |
| `4` | 4 | `logical_bytes` (`i64=8`, `u8=1`, `bool=1`, `void=0`) |
| `8` | 4 | `is_const` (`0`/`1`) |
| `12` | 4 | `is_const_expr` (`0`/`1`) |
| `16` | 8 | `const_val` (folded value for `u8` / div-zero checks) |
| `24` | 8 | `reserved` (`0`) |

### `FuncEntry` — 64 bytes
| Offset | Size | Field |
| ---: | ---: | :--- |
| `0` | 4 | `sym_id` |
| `4` | 4 | `ret_type` |
| `8` | 4 | `param_count` |
| `12` | 4 | `frame_slots` (total 8-byte slots incl. params + locals + temps) |
| `16` | 4 | `frame_bytes` (16-byte aligned allocated stack size) |
| `20` | 4 | `ir_start` |
| `24` | 4 | `ir_count` |
| `28` | 4 | `label_count` |
| `32` | 4 | `name_off` |
| `36` | 4 | `name_len` |
| `40` | 24 | `param_types[6]` (6 × 4-byte `type_id`) |

### `IROp` — 32 bytes
| Offset | Size | Field |
| ---: | ---: | :--- |
| `0` | 4 | `op` (`OP_*`) |
| `4` | 4 | `type` (`TYPE_*`) |
| `8` | 4 | `dst` (slot id / label id / func id) |
| `12` | 4 | `src1` (slot id / immediate low) |
| `16` | 4 | `src2` (slot id / label id / line) |
| `20` | 4 | `line` (source line for error reporting) |
| `24` | 8 | `imm` (64-bit immediate for `OP_CONST`) |

### `MemReport` — 64 bytes (1-to-1 with `func_buf` index)
| Offset | Size | Field |
| ---: | ---: | :--- |
| `0` | 4 | `alloc_bytes` |
| `4` | 4 | `used_bytes` (sum of logical sizes of read locals/params) |
| `8` | 4 | `pad_bytes` (`alloc_bytes - used_bytes`) |
| `12` | 4 | `unused_count` |
| `16` | 4 | `is_recursive` (`0` = BOUNDED, `1` = UNBOUNDED) |
| `20` | 44 | `reserved` (`0`) |

### `DiagEntry` — 64 bytes (`err_buf` & `warn_buf`)
| Offset | Size | Field |
| ---: | ---: | :--- |
| `0` | 4 | `code` (e.g., `203` for `E203`, `301` for `W301`) |
| `4` | 4 | `stage` (`1`=CODE, `2`=TYPE, `3`=MEM, `4`=VERDICT) |
| `8` | 4 | `line` |
| `12` | 4 | `col` |
| `16` | 4 | `len` |
| `20` | 4 | `reserved` (`0`) |
| `24` | 8 | `detail_ptr` (optional extra text, `0` if none) |
| `32` | 8 | `aux_ptr` (optional context label/value ptr, `0` if none) |
| `40` | 24 | `reserved2` (`0`) |

---

## 6. Enum Constants (`TOK_*`, `NODE_*`, `OP_*`)

### Token Kinds (`Token.kind`)
```asm
.equ TOK_EOF,      0
.equ TOK_IDENT,    1
.equ TOK_INT,      2
.equ TOK_FUNCTION, 10   # var=11, const=12, return=13, if=14, else=15, while=16
                        # break=17, continue=18, write=19, true=20, false=21
                        # i64=22, u8=23, bool=24, void=25
.equ TOK_LPAREN,   40   # )=41, {=42, }=43, :=44, ;=45, ,=46, ==47(assign)
                        # +=48, -=49, *=50, /=51, %=52, ===53, !=54
                        # <=55(<), <=56, >=57(>), >=58, &&=59, ||=60, !=61
```

### AST Node Kinds (`ASTNode.kind`)
```asm
.equ NODE_PROGRAM,   1   # FUNC=2, PARAM=3, BLOCK=4, VAR_DECL=5, ASSIGN=6
.equ NODE_IF,        7   # WHILE=8, BREAK=9, CONTINUE=10, RETURN=11, WRITE=12
.equ NODE_CALL_STMT, 13
.equ NODE_INT,       20  # BOOL=21, IDENT=22, UNARY=23, BINARY=24, CALL=25
```

### IR Opcode Enum (`IROp.op`)

```asm
.equ OP_FUNC_BEGIN, 1
.equ OP_FUNC_END,   2
.equ OP_LABEL,      3
.equ OP_CONST,      4
.equ OP_COPY,       5
.equ OP_ADD,        6
.equ OP_SUB,        7
.equ OP_MUL,        8
.equ OP_DIV,        9
.equ OP_MOD,        10
.equ OP_NEG,        11
.equ OP_EQ,         12
.equ OP_NE,         13
.equ OP_LT,         14
.equ OP_LE,         15
.equ OP_GT,         16
.equ OP_GE,         17
.equ OP_NOT,        18
.equ OP_JMP,        19
.equ OP_JZ,         20
.equ OP_ARG,        21
.equ OP_CALL,       22
.equ OP_RET,        23
.equ OP_WRITE,      24
```

---

## 7. Chained FNV-1a Stage IDs (`stage0/core/hash.s`)

- **Offset basis:** `0xcbf29ce484222325`
- **Prime:** `0x100000001b3`
- **Update step (per byte `b`):** `hash = (hash ^ b) * prime`
- **Chain:**
  - `ID₁ = fnv1a(BASIS, "CODE_v1", source_buf[0..source_len], ast_buf[0..ast_bytes])`
  - `ID₂ = fnv1a(ID₁,   "TYPE_v1", type_buf[0..type_bytes])`
  - `ID₃ = fnv1a(ID₂,   "MEM_v1",  ir_buf[0..ir_bytes], mem_report_buf[0..mem_bytes])`

---

## 8. Generated User Program Runtime (`codegen_x64.s`)

- `_start`: calls `main`, moves `%rax` → `%rdi`, invokes `sys_exit` (`60`).
- `rt_write_i64(rdi = value)`: formats signed 64-bit integer (handles `0`, negative numbers, and `INT64_MIN = -9223372036854775808`), appends `\n`, calls `sys_write(1, buf, len)`.
- Function frames: `push %rbp; mov %rsp, %rbp; sub $frame_bytes, %rsp` (16-byte aligned); parameters `0..5` spilled from `rdi, rsi, rdx, rcx, r8, r9` into their assigned local slots.

---

## 9. Debugging Commands (WSL Ubuntu)

```bash
./build.sh build
readelf -d build/assay0                        # confirm zero NEEDED (no libc)
objdump -d -M intel build/assay0 | less        # inspect generated machine code
gdb ./build/assay0                             # step through compiler stages
./build/assay0 file.asy build/out.s --dump-ir  # inspect flat IR & verdict box
```
