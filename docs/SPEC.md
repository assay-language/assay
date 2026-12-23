# Assay v0.2 Language Specification

**Status:** Self-hosting upgrade baseline (`stage0` v0.2 → `compiler/`)  
**Target:** Linux `x86_64` only · zero `libc` · direct syscalls  
**File extension:** `.asy`

---

## 1. Types (4 Scalars + Fixed Arrays)

| Type | Logical Size | Storage Stride (`stage0`) | Range / Values | Notes |
| :--- | ---: | ---: | :--- | :--- |
| `i64` | 8 bytes | 8 bytes | `-2^63` .. `2^63 - 1` | Primary signed integer type |
| `u8` | 1 byte | 8 bytes | `0` .. `255` | Literal range checked at compile time; arithmetic & bitwise masked with `0xff` |
| `bool` | 1 byte | 8 bytes | `true`, `false` | Required for `if`, `while`, `&&`, `\|\|`, `!` |
| `void` | 0 bytes | — | — | Allowed as function return type only |
| `array[T, N]` | `N × sizeof(T)` | `N × 8` bytes | `N` elements of `T` | `T` ∈ `{i64, u8, bool}`; `N` is a compile-time integer constant `>= 1` |

- **No implicit conversions** between any two types (`if (1)` and `true + 1` are errors). Bare integer literals adapt to an expected `u8` context with compile-time `0..255` range verification.
- **Array restrictions in v0.2:** No `array[void, N]`, no nested arrays (`array[array[...], N]`), no passing or returning arrays by value. Access elements via `a[i]` (`i` must be `i64`).
- **No strings, structs, pointers, heap, or floats** in v0.2.

---

## 2. Lexical Rules

- **Whitespace:** space, tab, `\r`, `\n` (ignored outside tokens).
- **Comments:** `//` to end of line.
- **Identifiers:** `[A-Za-z_][A-Za-z0-9_]*` (case-sensitive, max length 31 bytes in `stage0`).
- **Integer literals:** decimal digits `[0-9]+` (hex/binary deferred).
- **Boolean literals:** `true`, `false`.
- **Keywords:** `function`, `var`, `const`, `return`, `if`, `else`, `while`, `break`, `continue`, `write`, `i64`, `u8`, `bool`, `void`, `true`, `false`, `array`.
- **Punctuation & Operators:** `(`, `)`, `{`, `}`, `[`, `]`, `:`, `;`, `,`, `=`, `+`, `-`, `*`, `/`, `%`, `&`, `|`, `^`, `~`, `<<`, `>>`, `==`, `!=`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`.
- `++`/`--` and compound assignments (`+=`, `-=`, etc.) are **not** in v0.2.

---

## 3. Grammar (EBNF)

```ebnf
program           = { func_decl | static_array_decl } ;

func_decl         = "function" IDENT "(" [ param_list ] ")" ":" type block ;
param_list        = param { "," param } ;          (* max 6 params in v0.2 *)
param             = IDENT ":" scalar_type ;

scalar_type       = "i64" | "u8" | "bool" | "void" ;
array_type        = "array" "[" ( "i64" | "u8" | "bool" ) "," INT_LIT "]" ;
decl_type         = scalar_type | array_type ;

static_array_decl = ( "var" | "const" ) IDENT ":" array_type "=" array_init ";" ;
array_init        = "[" expr ";" INT_LIT "]"
                  | "[" expr { "," expr } "]" ;

block             = "{" { stmt } "}" ;

stmt              = var_decl
                  | const_decl
                  | assign_stmt
                  | index_assign_stmt
                  | if_stmt
                  | while_stmt
                  | break_stmt
                  | continue_stmt
                  | return_stmt
                  | write_stmt
                  | call_stmt ;

var_decl          = "var"   IDENT ":" decl_type "=" ( array_init | expr ) ";" ;
const_decl        = "const" IDENT ":" decl_type "=" ( array_init | expr ) ";" ;
assign_stmt       = IDENT "=" expr ";" ;
index_assign_stmt = IDENT "[" expr "]" "=" expr ";" ;

if_stmt           = "if" "(" expr ")" block
                    [ "else" ( if_stmt | block ) ] ;

while_stmt        = "while" "(" expr ")" block ;
break_stmt        = "break" ";" ;
continue_stmt     = "continue" ";" ;

return_stmt       = "return" [ expr ] ";" ;
write_stmt        = "write" "(" expr ")" ";" ;
call_stmt         = IDENT "(" [ arg_list ] ")" ";" ;
arg_list          = expr { "," expr } ;

expr              = logic_or ;
logic_or          = logic_and { "||" logic_and } ;
logic_and         = bit_or    { "&&" bit_or } ;
bit_or            = bit_xor   { "|" bit_xor } ;
bit_xor           = bit_and   { "^" bit_and } ;
bit_and           = equality  { "&" equality } ;
equality          = compare   { ( "==" | "!=" ) compare } ;
compare           = shift     { ( "<" | "<=" | ">" | ">=" ) shift } ;
shift             = additive  { ( "<<" | ">>" ) additive } ;
additive          = term      { ( "+" | "-" ) term } ;
term              = unary     { ( "*" | "/" | "%" ) unary } ;
unary             = ( "-" | "!" | "~" ) unary | primary ;
primary           = INT_LIT
                  | "true" | "false"
                  | IDENT [ "(" [ arg_list ] ")" | "[" expr "]" ]
                  | "(" expr ")" ;
```

### Strict Rules
1. **Single variable rule:** both `: type` and `= init;` are always required. No uninitialized variables, no type inference.
2. **Entry point:** `function main(): i64 { ... }` (zero parameters) is required. Its return value becomes the Linux exit code (`0..255`).
3. **Immutability:** `const` variables and `const` arrays (including their elements `c[i] = ...`) cannot be reassigned.
4. **Control flow:** parentheses around conditions and `{ }` around blocks are always required.
5. **Loop keywords:** `break;` and `continue;` are valid only inside a `while` loop.
6. **Returns:** non-`void` functions must return a matching value on every path; `void` functions may use bare `return;` or fall off the end.
7. **Short-circuiting:** `&&` and `||` short-circuit (right-hand side is skipped when the result is already determined).
8. **Bitwise operations:** `&`, `|`, `^`, `~`, `<<`, `>>` require numeric operands (`i64` or `u8`) of matching type and yield the same type. `>>` is a **logical (zero-fill) right shift** (`shrq` on `x86_64`) so bit extraction and FNV-1a hashing work cleanly without sign-extension. Shift counts are masked by hardware (`& 63`). Results for `u8` are masked with `0xff`.
9. **Array semantics & bounds:**
   - Top-level `static_array_decl` arrays reside in `.bss` and are visible across all functions.
   - Local `array[T, N]` variables reside on the function stack frame.
   - `[val; N]` fills all `N` elements with `val` (fill count must equal declared `N`).
   - `[e0, e1, ...]` initializes elements in order (element count must equal declared `N`).
   - Constant out-of-bounds indices (`i < 0` or `i >= N`) are rejected at compile time (`E305`).
   - Dynamic indices are bounds-checked at runtime and abort cleanly if `i < 0 || i >= N`.

---

## 4. Built-in Functions (v0.2)

All built-ins are lowered directly to IR opcodes / Linux syscalls with zero `libc`.

| Built-in | Signature | Behavior |
| :--- | :--- | :--- |
| `write` | `write(x: i64): void` | Prints signed decimal integer + `\n` to stdout (`fd = 1`) via `sys_write`. |
| `write_byte` | `write_byte(b: u8): void` | Writes 1 raw byte to stdout (`fd = 1`) via `sys_write` (Stage 10 helper). |
| `arg_count` | `arg_count(): i64` | Returns `argc` from the Linux initial stack frame. |
| `arg_len` | `arg_len(i: i64): i64` | Returns byte length of `argv[i]`, or `-1` if `i < 0` or `i >= argc`. |
| `arg_byte` | `arg_byte(i: i64, j: i64): i64` | Returns byte `argv[i][j]` (`0..255`), or `-1` if `i` or `j` is out of bounds. |
| `file_open_read` | `file_open_read(arg_idx: i64): i64` | Opens `argv[arg_idx]` read-only (`O_RDONLY`), returns `fd >= 0` or `< 0` on error. |
| `file_open_write` | `file_open_write(arg_idx: i64): i64` | Opens `argv[arg_idx]` (`O_WRONLY \| O_CREAT \| O_TRUNC`, mode `0644`), returns `fd >= 0` or `< 0`. |
| `file_read` | `file_read(fd: i64): i64` | Reads 1 byte via `sys_read`; returns `0..255` or `-1` on EOF/error. |
| `file_write` | `file_write(fd: i64, b: i64): i64` | Writes low byte of `b` via `sys_write`; returns `1` or `< 0` on error. |
| `file_close` | `file_close(fd: i64): i64` | Closes `fd` via `sys_close`; returns `0` or `< 0` on error. |

---

## 5. Pipeline & Verification Rules

```text
1. CODE CHECKER     → AST + ID₁ (FNV-1a over "CODE_v1", source, AST)
2. TYPE CHECKER     → Type Table + ID₂ (FNV-1a over ID₁, "TYPE_v1", Type Table)
3. IR LOWERING      → Flat 32-byte IR instructions & labels
4. MEMORY CHECKER   → Memory Report + ID₃ (FNV-1a over ID₂, "MEM_v1", IR, Report)
5. FINAL VERDICT    → Recomputes ID₁→ID₂→ID₃ + independent IR audit → APPROVED / REJECTED
6. CODEGEN          → Emits Linux x86_64 .s (only if verdict_ok == 1)
```

---

## 6. Error & Warning Catalog

All codes map directly to pipeline stages. Each entry in `stage0/core/diagnostics.s` owns a default message and an **optional** `hint:` string (shown only when an accurate, concrete fix exists).

### System / I/O — `E0xx` (exit `1`)
| Code | Trigger |
| :--- | :--- |
| `E001` | Invalid CLI arguments / input file not found or unreadable |
| `E002` | Source file exceeds static `source_buf` limit |
| `E003` | Static compiler table full (tokens, AST, symbols, functions, IR) |

### `CODE CHECKER` — `E1xx` (exit `2`)
| Code | Trigger |
| :--- | :--- |
| `E101` | Unexpected / invalid character |
| `E102` | Unexpected token / syntax error |
| `E103` | Missing `;` |
| `E104` | Missing `(` or `)` |
| `E105` | Missing `{` or `}` |
| `E106` | Missing initial value in `var`/`const` declaration |
| `E107` | Missing required `function main(): i64` |
| `E108` | Duplicate function, static array, or variable name in same scope |
| `E109` | Undefined variable, array, or function |
| `E110` | `break;` or `continue;` used outside `while` loop |
| `E111` | Non-`void` function missing return on all paths |
| `E112` | Too many function parameters (max 6 in v0.2) |
| `E113` | Identifier too long (> 31 bytes) or integer literal overflow |
| `E114` | `function main` must take zero parameters and return `i64` |
| `E115` | Missing `[` or `]` |
| `E116` | Invalid array length (must be positive compile-time integer constant `>= 1`) |
| `E117` | Nested arrays or arrays as function parameters/return types are not allowed in v0.2 |
| `E118` | Invalid array initializer (empty list or malformed `[val; N]`) |

### `TYPE CHECKER` — `E2xx` (exit `3`)
| Code | Trigger |
| :--- | :--- |
| `E201` | Condition in `if`/`while` is not `bool` |
| `E202` | Operand type mismatch for operator (arithmetic, comparison, logical, bitwise) |
| `E203` | Cannot reassign immutable `const` variable |
| `E204` | Integer literal out of range for `u8` (`0..255`) |
| `E205` | `void` cannot be used as a variable or parameter type |
| `E206` | Function call argument count mismatch |
| `E207` | Function call argument type mismatch |
| `E208` | Return value type does not match function signature |
| `E209` | `write(x);` requires `i64` |
| `E210` | Assigned expression type does not match variable type |
| `E211` | `void` function call cannot be used as a value in an expression |
| `E212` | Missing value on `return;` in non-`void` function (or value returned from `: void`) |
| `E213` | Array element type cannot be `void` |
| `E214` | Array initializer length does not match declared length `N` |
| `E215` | Array initializer element type does not match declared element type `T` |
| `E216` | Array index expression must have type `i64` |
| `E217` | Cannot index non-array symbol (or use array name as a scalar value) |
| `E218` | Cannot assign to element of immutable `const` array |
| `E219` | Built-in function argument count or type mismatch (`arg_*`, `file_*`, `write_byte`) |

### `MEMORY CHECKER` — `E3xx` (exit `4`) & `W3xx` (warnings)
| Code | Kind | Trigger |
| :--- | :--- | :--- |
| `E301` | Error | Constant division by `0` |
| `E302` | Error | Constant modulo by `0` |
| `E303` | Error | Stack slot index out of bounds |
| `E304` | Error | Function stack frame exceeds `65536` bytes |
| `E305` | Error | Constant array index out of bounds (`index < 0` or `index >= N`) |
| `E306` | Error | Static array total `.bss` size exceeds safety limit |
| `W301` | Warning | Unused variable/array wastes stack frame bytes (non-blocking) |

### `FINAL VERDICT CHECKER` — `E4xx` (exit `5`)
| Code | Trigger |
| :--- | :--- |
| `E401` | Stage ID chain mismatch (`ID₁`, `ID₂`, or `ID₃` invalid / tampered / skipped) |
| `E402` | IR jump target label does not exist inside the same function |
| `E403` | IR slot index ≥ `frame_slots` |
| `E404` | IR operand type mismatch |
| `E405` | Non-`void` function missing terminal `OP_RET` |
| `E406` | Disallowed opcode or syscall requested (allowed: `read`, `write`, `open`, `close`, `exit`) |
| `E407` | Frame size exceeds safety cap (`65536` bytes) |
| `E408` | IR array instruction references invalid array id or out-of-bounds static array |

---

## 7. Diagnostic & Verdict UI

- **Multiple errors:** Collects up to `16` errors + `16` warnings per compile run (prints `... and N more` if exceeded).
- **ANSI colors (default on):**
  - Bold Red (`\033[1;31m`): errors, `FAIL`, `REJECTED`, `^^^` underlines
  - Bold Yellow (`\033[1;33m`): warnings (`W3xx`), `SKIP`
  - Bold Green (`\033[1;32m`): `PASS`, `APPROVED`
  - Bold Cyan (`\033[1;36m`): stage names, `ID₁–ID₃`, `hint:`
  - Dim Gray (`\033[2m`): Unicode box borders (`╭─│╰`, `╔═║╚`), line numbers, context line
- **Span rendering:** Displays 1 preceding line of context (when available), the offending line, and a `^^^` underline matching the exact token `(line, col, len)`.
- **Always-printed Final Verdict Box:** Printed on every compile (both `APPROVED` and `REJECTED`), showing each stage's `PASS` / `FAIL` / `SKIP` state, chained hex IDs, error/warning counts, and whether `.s` output was emitted.

---

## 8. CLI & Exit Codes

```text
assay0 <input.asy> <output.s> [--dump-ir] [--test-tamper-ir]
```

| Flag | Effect |
| :--- | :--- |
| `--dump-ir` | Prints the lowered flat IR table after `IR LOWERING` |
| `--test-tamper-ir` | Flips 1 byte in `ir_buf` after `MEMORY CHECKER` to verify `FINAL VERDICT` catches post-check tampering |

| Exit Code | Meaning |
| ---: | :--- |
| `0` | `APPROVED` — `<output.s>` written |
| `1` | Usage / file I/O / static buffer overflow |
| `2` | Rejected by `CODE CHECKER` |
| `3` | Rejected by `TYPE CHECKER` |
| `4` | Rejected by `MEMORY CHECKER` |
| `5` | Rejected by `FINAL VERDICT CHECKER` |

---

## 9. Roadmap Beyond v0.2
- **v0.3+:** `structs`, strings/slices, heap (`alloc`/`free`) with leak/double-free/use-after-free checks, dynamic `mmap` compiler arenas, SHA-256 hash option, 7+ stack-passed params, optimizer before Final Verdict, optional ARM64 and direct ELF64 backends.
