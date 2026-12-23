# Assay (`.asy`) — Stage-by-Stage Build Roadmap (v0.2 Self-Hosting)

**Completed:** Assay **v0.1 (`stage0`)** is complete, verified (**18/18 tests passing**, zero `libc`), and pushed (`68ad143` on `main`).  
**Goal of v0.2:** Upgrade `stage0` just enough (bitwise + `array[T, N]` + `argv` + file I/O), rewrite the compiler in **Assay `.asy`**, and prove `assay2 == assay3` byte-for-byte.

**Status legend:** `[ ]` Pending · `[~]` In Progress · `[x]` Done

---

## Part A — Minimal `stage0` Upgrades (Assembly)

### [x] Stage 1 — v0.2 Spec & Error Codes
- **Files:** `docs/SPEC.md`, `docs/STAGE0.md`
- **Task:** Document bitwise ops (`& | ^ ~ << >>`), locked array syntax (`var a: array[T, N] = [1, 2];`, `[0; N]`, `a[i]`, top-level static arrays), `argv` & file I/O built-ins, and new error codes.

### [x] Stage 2 — Bitwise Ops (Frontend & Type Checker)
- **Files:** `stage0/frontend/code_checker.s`, `stage0/checkers/type_checker.s`, `stage0/core/diagnostics.s`
- **Task:** Add `&`, `|`, `^`, `~`, `<<`, `>>` tokens, precedence, AST nodes, and strict numeric type checks (`i64`/`u8`).

### [x] Stage 3 — Bitwise Ops (IR, Checkers, Codegen & Tests)
- **Files:** `stage0/ir/ir_lower.s`, `stage0/checkers/memory_checker.s`, `stage0/checkers/verdict_checker.s`, `stage0/backend/codegen_x64.s`, `tests/`
- **Task:** Lower, audit, and emit `x86_64` instructions for all 6 bitwise ops; add pass/fail tests.

### [x] Stage 4 — Array Syntax (Frontend & Type Checker)
- **Files:** `stage0/frontend/code_checker.s`, `stage0/checkers/type_checker.s`, `stage0/core/diagnostics.s`
- **Task:** Parse & type-check `array[T, N]`, `[a, b, c]`, `[val; N]`, `arr[i]` read/write, and top-level static arrays outside functions.

### [x] Stage 5 — Array IR Lowering
- **Files:** `stage0/ir/ir_lower.s`
- **Task:** Lower local stack arrays, top-level static `.bss` arrays, fill loops, element lists, and `arr[i]` load/store IR ops.

### [ ] Stage 6 — Array Memory & Verdict Checks
- **Files:** `stage0/checkers/memory_checker.s`, `stage0/checkers/verdict_checker.s`
- **Task:** Account array bytes (`Alloc`/`Used`/`Pad`), reject constant out-of-bounds indices, and audit array IR ops in Final Verdict.

### [ ] Stage 7 — Array Codegen & Tests
- **Files:** `stage0/backend/codegen_x64.s`, `tests/`
- **Task:** Emit `.bss` static arrays, local array slots, element indexing, and runtime bounds-check aborts; add pass/fail tests.

### [ ] Stage 8 — CLI `argv` Built-ins
- **Files:** `stage0/` pipeline stages + `tests/`
- **Task:** Add `arg_count()`, `arg_len(i)`, and `arg_byte(i, j)` using Linux initial stack `argc`/`argv` (zero `libc`); add test.

### [ ] Stage 9 — User-Callable Linux File I/O Built-ins
- **Files:** `stage0/` pipeline stages + `stage0/checkers/verdict_checker.s` + `tests/`
- **Task:** Add `file_open_read`, `file_open_write`, `file_read`, `file_write`, `file_close` + update Verdict syscall allowlist (`read`, `write`, `open`, `close`, `exit`); add test.

### [ ] Stage 10 — v0.2 `stage0` Integration Check
- **Files:** `build.sh`, `tests/`
- **Task:** Add `write_byte(u8)` (if needed), support concatenating multi-file `compiler/` `.asy` sources, and verify all v0.1 + v0.2 tests pass.

---

## Part B — Self-Hosted Compiler (`compiler/` in Assay `.asy`)

### [ ] Stage 11 — `compiler/core/memory.asy`
- **Task:** Static top-level arrays & shared state for source, tokens, AST, symbols, types, functions, IR, memory report, errors/warnings, IDs, and output `.s`.

### [ ] Stage 12 — `compiler/core/io.asy` & `compiler/core/hash.asy`
- **Task:** File I/O helpers, decimal/hex/string writers, and 64-bit chained FNV-1a hashing using Assay bitwise ops.

### [ ] Stage 13 — `compiler/core/diagnostics.asy`
- **Task:** Central error catalog (`E0xx`–`E4xx`, `W3xx` + optional `hint:`), ANSI Unicode cards, dynamic-width Memory Table, and Final Verdict Box.

### [ ] Stage 14 — `compiler/frontend/code_checker.asy`
- **Task:** Port lexer, recursive-descent parser (v0.1 + bitwise + `array[T, N]`), two-pass scopes, checks, and `ID₁`.

### [ ] Stage 15 — `compiler/checkers/type_checker.asy`
- **Task:** Port strict type checking (`i64`, `u8`, `bool`, `void`, `array[T, N]`, bitwise, `const`, `argv`/file built-ins) and `ID₂`.

### [ ] Stage 16 — `compiler/ir/ir_lower.asy`
- **Task:** Port flat 32-byte IR lowering (short-circuit `&&`/`||`, arrays, bitwise, syscalls) and `--dump-ir`.

### [ ] Stage 17 — `compiler/checkers/memory_checker.asy` & `verdict_checker.asy`
- **Task:** Port `Alloc`/`Used`/`Pad`, `W301`, const div/mod `0`, array bounds, Floyd-Warshall recursion, `ID₃`, independent IR audit, and `--test-tamper-ir`.

### [ ] Stage 18 — `compiler/backend/codegen_x64.asy` & `compiler/main.asy`
- **Task:** Port hard `verdict_ok == 1` gate, AT&T `x86_64` `.s` emitter, CLI parsing, and exit codes `0–5`.

---

## Part C — Self-Hosting Proof & Cutover

### [ ] Stage 19 — 3-Stage Bootstrap Verification
- **Task:** Compile `compiler/` with `assay0` → `build/assay1` → `build/assay2` → `build/assay3`; confirm `cmp` shows **`assay2 == assay3` byte-for-byte** and run full test suite (`tests/` + `showcase.asy`).

### [ ] Stage 20 — Cutover & CI Update
- **Task:** Save backup seed binary in `bootstrap/`, archive or remove `stage0/`, update `build.sh`, `README.md`, and `.github/workflows/ci.yml` to build with self-hosted Assay; verify green CI.

---

## Permanent Rules (Apply to Every Stage)
- Zero C, C++, Python, Rust, Go, LLVM, or `libc`
- Linux `x86_64` only until v0.3+ (`as` + `ld`)
- **Max 5 files per folder**
- One-way stage boundaries (no checker mutates an earlier stage's output)
- 2-line register contract comment above every Assembly routine
- Update this file (`[x]`), run tests, and commit after each completed stage
