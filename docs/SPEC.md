# Assay v0.1 Language Specification

**Status:** Stage-0 baseline (research language)  
**Target:** Linux `x86_64` only · zero `libc` · direct syscalls  
**File extension:** `.asy`

---

## 1. Types (4 Total)

| Type | Logical Size | Range / Values | Notes |
| :--- | ---: | :--- | :--- |
| `i64` | 8 bytes | `-2^63` .. `2^63 - 1` | Primary signed integer type |
| `u8` | 1 byte | `0` .. `255` | Literal range checked at compile time |
| `bool` | 1 byte | `true`, `false` | Required for `if`, `while`, `&&`, `\|\|`, `!` |
| `void` | 0 bytes | — | Allowed as function return type only |

- **No implicit conversions** between any two types (`if (1)` and `true + 1` are errors).
- **No strings, arrays, structs, pointers, heap, globals, or floats** in v0.1.

---

## 2. Lexical Rules

- **Whitespace:** space, tab, `\r`, `\n` (ignored outside tokens).
- **Comments:** `//` to end of line.
- **Identifiers:** `[A-Za-z_][A-Za-z0-9_]*` (case-sensitive, max length 31 bytes in `stage0`).
- **Integer literals:** decimal digits `[0-9]+` (hex/binary deferred).
- **Boolean literals:** `true`, `false`.
- **Keywords:** `function`, `var`, `const`, `return`, `if`, `else`, `while`, `break`, `continue`, `write`, `i64`, `u8`, `bool`, `void`, `true`, `false`.
- **Punctuation & Operators:** `(`, `)`, `{`, `}`, `:`, `;`, `,`, `=`, `+`, `-`, `*`, `/`, `%`, `==`, `!=`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`.
- Bitwise operators (`&`, `|`, `^`, `~`, `<<`, `>>`), `++`/`--`, and compound assignments (`+=`, `-=`, etc.) are **not** in v0.1.

---

## 3. Grammar (EBNF)

```ebnf
program     = { func_decl } ;

func_decl   = "function" IDENT "(" [ param_list ] ")" ":" type block ;
param_list  = param { "," param } ;          (* max 6 params in v0.1 *)
param       = IDENT ":" type ;

type        = "i64" | "u8" | "bool" | "void" ;

block       = "{" { stmt } "}" ;

stmt        = var_decl
            | const_decl
            | assign_stmt
            | if_stmt
            | while_stmt
            | break_stmt
            | continue_stmt
            | return_stmt
            | write_stmt
            | call_stmt ;

var_decl    = "var"   IDENT ":" type "=" expr ";" ;
const_decl  = "const" IDENT ":" type "=" expr ";" ;
assign_stmt = IDENT "=" expr ";" ;

if_stmt     = "if" "(" expr ")" block
              [ "else" ( if_stmt | block ) ] ;

while_stmt  = "while" "(" expr ")" block ;
break_stmt  = "break" ";" ;
continue_stmt = "continue" ";" ;

return_stmt = "return" [ expr ] ";" ;
write_stmt  = "write" "(" expr ")" ";" ;
call_stmt   = IDENT "(" [ arg_list ] ")" ";" ;
arg_list    = expr { "," expr } ;

expr        = logic_or ;
logic_or    = logic_and { "||" logic_and } ;
logic_and   = equality  { "&&" equality } ;
equality    = compare   { ( "==" | "!=" ) compare } ;
compare     = additive  { ( "<" | "<=" | ">" | ">=" ) additive } ;
additive    = term      { ( "+" | "-" ) term } ;
term        = unary     { ( "*" | "/" | "%" ) unary } ;
unary       = ( "-" | "!" ) unary | primary ;
primary     = INT_LIT
            | "true" | "false"
            | IDENT [ "(" [ arg_list ] ")" ]
            | "(" expr ")" ;
```

### Strict Rules
1. **Single variable rule:** both `: type` and `= expr;` are always required. No uninitialized variables, no type inference.
2. **Entry point:** `function main(): i64 { ... }` (zero parameters) is required. Its return value becomes the Linux exit code (`0..255`).
3. **Immutability:** `const` variables cannot be reassigned.
4. **Control flow:** parentheses around conditions and `{ }` around blocks are always required.
5. **Loop keywords:** `break;` and `continue;` are valid only inside a `while` loop.
6. **Returns:** non-`void` functions must return a matching value on every path; `void` functions may use bare `return;` or fall off the end.
7. **Built-in `write(x);`:** accepts **`i64` only**; prints decimal digits followed by `\n` to stdout (`fd = 1`) via Linux `sys_write`.
8. **Short-circuiting:** `&&` and `||` short-circuit (right-hand side is skipped when the result is already determined).

---

## 4. Pipeline & Verification Rules

```text
1. CODE CHECKER     → AST + ID₁ (FNV-1a over "CODE_v1", source, AST)
2. TYPE CHECKER     → Type Table + ID₂ (FNV-1a over ID₁, "TYPE_v1", Type Table)
3. IR LOWERING      → Flat 32-byte IR instructions & labels
4. MEMORY CHECKER   → Memory Report + ID₃ (FNV-1a over ID₂, "MEM_v1", IR, Report)
5. FINAL VERDICT    → Recomputes ID₁→ID₂→ID₃ + independent IR audit → APPROVED / REJECTED
6. CODEGEN          → Emits Linux x86_64 .s (only if verdict_ok == 1)
```

---

## 5. Error & Warning Catalog

All codes map directly to pipeline stages. Each entry in `stage0/core/diagnostics.s` owns a default message and an **optional** `hint:` string (shown only when an accurate, concrete fix exists).

### System / I/O — `E0xx` (exit `1`)
| Code | Trigger |
| :--- | :--- |
| `E001` | Invalid CLI arguments / input file not found or unreadable |
| `E002` | Source file exceeds `65536` bytes (`source_buf` limit) |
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
| `E108` | Duplicate function or variable name in same scope |
| `E109` | Undefined variable or function |
| `E110` | `break;` or `continue;` used outside `while` loop |
| `E111` | Non-`void` function missing return on all paths |
| `E112` | Too many function parameters (max 6 in v0.1) |
| `E113` | Identifier too long (> 31 bytes) or integer literal overflow |
| `E114` | `function main` must take zero parameters and return `i64` |

### `TYPE CHECKER` — `E2xx` (exit `3`)
| Code | Trigger |
| :--- | :--- |
| `E201` | Condition in `if`/`while` is not `bool` |
| `E202` | Operand type mismatch for operator |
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

### `MEMORY CHECKER` — `E3xx` (exit `4`) & `W3xx` (warnings)
| Code | Kind | Trigger |
| :--- | :--- | :--- |
| `E301` | Error | Constant division by `0` |
| `E302` | Error | Constant modulo by `0` |
| `E303` | Error | Stack slot index out of bounds |
| `E304` | Error | Function stack frame exceeds `65536` bytes |
| `W301` | Warning | Unused variable wastes stack frame bytes (non-blocking) |

### `FINAL VERDICT CHECKER` — `E4xx` (exit `5`)
| Code | Trigger |
| :--- | :--- |
| `E401` | Stage ID chain mismatch (`ID₁`, `ID₂`, or `ID₃` invalid / tampered / skipped) |
| `E402` | IR jump target label does not exist inside the same function |
| `E403` | IR slot index ≥ `frame_slots` |
| `E404` | IR operand type mismatch |
| `E405` | Non-`void` function missing terminal `OP_RET` |
| `E406` | Disallowed syscall requested |
| `E407` | Frame size exceeds safety cap (`65536` bytes) |

---

## 6. Diagnostic & Verdict UI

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

## 7. CLI & Exit Codes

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

## 8. Roadmap Beyond v0.1
- **v0.2 (Self-Hosting):** fixed `i64`/`u8` arrays, user-callable Linux file I/O syscalls, `argv`, bitwise ops, self-hosted `compiler/` verified via `assay1 == assay2`.
- **v0.3+:** `structs`, strings/slices, heap (`alloc`/`free`) with leak/double-free/use-after-free checks, dynamic `mmap` compiler arenas, SHA-256 hash option, 7+ stack-passed params, optimizer before Final Verdict, optional ARM64 and direct ELF64 backends.
