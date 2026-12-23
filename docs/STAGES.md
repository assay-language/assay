# Assay (`.asy`) — Stage-by-Stage Build Roadmap

Use this checklist to build and verify **Assay** one stage at a time. Each stage ends with a working build/check and a clean `git` commit before moving to the next.

**Status legend:** `[ ]` Pending · `[~]` In Progress · `[x]` Done

---

## Assay v0.1 (`stage0` — Pure Linux `x86_64` Assembly)

### [x] Stage 1 — Repository Setup, Build Script & Docs
- **Files:** `.gitignore`, `build.sh`, `README.md`, `.github/workflows/ci.yml`, `docs/SPEC.md`, `docs/STAGE0.md`
- **Goal:** Initialize local `git`, document v0.1 language rules + byte layouts + register contracts, set up pure `as` + `ld` build script and GitHub Actions CI (`ubuntu-latest`).
- **Done when:** `docs/` and root files are in place, `git` is initialized, and `./build.sh` runs cleanly (ready for `stage0/` sources).

### [x] Stage 2 — Core Runtime & Error/Verdict UI (`stage0/core/`)
- **Files:** `io.s`, `memory.s`, `hash.s`, `diagnostics.s`
- **Goal:**
  - Raw Linux `x86_64` syscalls (`open`, `read`, `write`, `close`, `exit`) + string/decimal/hex writers
  - Fixed static `.bss` buffers & tables (including `16` errors + `16` warnings cap; zero `malloc`/`libc`)
  - 64-bit chained FNV-1a digest helpers (`ID₁`, `ID₂`, `ID₃`)
  - Central error/warning catalog (`E1xx`–`E4xx`, `W3xx`) with optional `hint:` strings, ANSI colors (default on), Unicode box cards (1 context line + full-token `^^^` underline via `(line, col, len)`), Memory Report table, and always-printed Final Verdict Box
- **Done when:** All 4 `.s` files assemble with `as`, link with a tiny smoke test, and render a sample diagnostic card + Verdict Box cleanly in WSL Ubuntu.

### [x] Stage 3 — Code Checker (`stage0/frontend/code_checker.s`)
- **Files:** `stage0/frontend/code_checker.s`
- **Goal:**
  - Lexer (`//` comments, identifiers, numbers, `true`/`false`, keywords, operators, punctuation, spans)
  - Recursive-descent parser (full precedence: `||` < `&&` < `== !=` < `< <= > >=` < `+ -` < `* / %` < unary `- !`)
  - Strict single variable rule: `(var|const) name: type = expr;` (no strings, no bitwise, no `++`/`--`, no `+=`/`-=`)
  - Function syntax: `function name(params): type { ... }` (up to 6 params, `: void` allowed), required `function main(): i64`
  - `if (...) { ... } else if (...) { ... } else { ... }`, `while (...) { ... }`, `break;` / `continue;` (only inside `while`), scope/name resolution, return-path check
  - Multi-error collection (where recovery allows), emits `AST` + `ID₁`, exit code `2` on reject
- **Done when:** Valid `.asy` programs produce `AST` + `ID₁`, and all syntax/scope violations emit `E1xx` cards and exit `2`.

### [x] Stage 4 — Type Checker (`stage0/checkers/type_checker.s`)
- **Files:** `stage0/checkers/type_checker.s`
- **Goal:**
  - Strict exact types: `i64` (8 B), `u8` (1 B, literal range `0..255`), `bool` (1 B), `void` (0 B, return only)
  - Reject reassigning `const`, non-`bool` in `if`/`while`/`&&`/`||`/`!`, mismatched operand types, `void` vars/params, wrong arg count/type, wrong return type, and non-`i64` in `write(x);`
  - Collect multiple `E2xx` errors per run; emit `type_buf` + chained `ID₂`, exit code `3` on reject
- **Done when:** Valid typed programs produce `ID₂`, and every type error emits an `E2xx` card (with optional `hint:`) and exits `3`.

### [x] Stage 5 — IR Lowering (`stage0/ir/ir_lower.s`)
- **Files:** `stage0/ir/ir_lower.s`
- **Goal:**
  - Flatten validated `AST` + `type_buf` into 32-byte `IROp` records (`func_buf`, `ir_buf`)
  - Assign `rbp`-relative stack slots, resolve `break`/`continue` labels, lower short-circuit `&&`/`||` to `OP_JZ`/`OP_JMP`
  - Support `--dump-ir` printer for inspection
- **Done when:** Sample `.asy` programs dump clean, readable flat IR instructions matching every source construct.

### [x] Stage 6 — Memory Checker (`stage0/checkers/memory_checker.s`)
- **Files:** `stage0/checkers/memory_checker.s`
- **Goal:**
  - Compute per-function allocated stack bytes (16-byte aligned), logically used bytes, and padding/waste bytes
  - Emit `W301` warning for unused variables (non-blocking)
  - Reject constant division/modulo by `0`, slot index out of bounds, and static frame size > `65536` bytes (`E3xx`, exit `4`)
  - Build call matrix to classify each function as `STACK: BOUNDED` or `STACK: UNBOUNDED (recursion)`
  - Emit `mem_report_buf` + chained `ID₃`
- **Done when:** Memory Report table displays accurate byte stats & recursion status, and `E3xx` rules exit `4`.

### [x] Stage 7 — Final Verdict Checker (`stage0/checkers/verdict_checker.s`)
- **Files:** `stage0/checkers/verdict_checker.s`
- **Goal:**
  - Independently recompute and verify chained `ID₁ → ID₂ → ID₃` against live buffers
  - Run independent low-level IR audit: valid jump labels within same function, slot bounds `< frame_slots`, operand type consistency, non-`void` ends with `OP_RET`, syscall allowlist (`write`, `exit` only), frame cap ≤ `65536`
  - Support `--test-tamper-ir` (deliberately flips 1 IR byte after Memory Checker to prove tamper detection)
  - Always print the Final Verdict Box (`APPROVED` / `REJECTED`), exit code `5` on reject
- **Done when:** Valid programs print `APPROVED`, and `--test-tamper-ir` prints `E4xx` + `REJECTED` (exit `5`).

### [x] Stage 8 — Codegen & Compiler Entry Point (`stage0/backend/codegen_x64.s`, `stage0/main.s`)
- **Files:** `stage0/backend/codegen_x64.s`, `stage0/main.s`
- **Goal:**
  - Translate approved IR → readable Linux `x86_64` AT&T `.s` file (refuses to emit unless `verdict_ok == 1`)
  - Emit `_start` (calls `main`, passes `%rax` to `sys_exit`), 16-byte aligned frames, up to 6 System V AMD64 params (`rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`)
  - Emit `rt_write_i64` (positive, `0`, negative, `INT64_MIN`, appends `\n`, direct `sys_write`)
  - CLI: `assay0 <input.asy> <output.s> [--dump-ir] [--test-tamper-ir]`
  - Exit codes: `0` approved · `1` usage/I/O · `2` code · `3` type · `4` memory · `5` verdict
- **Done when:** Compiled `.asy` programs assemble/link with `as` + `ld` and execute with the expected stdout and exit code.

### [ ] Stage 9 — Full Test Suite & Final v0.1 Verification (`tests/`)
- **Files (≤ 5 per folder):**
  - `tests/pass/` (5 files)
  - `tests/fail_code/` (5 files — expect exit `2`)
  - `tests/fail_type/` (5 files — expect exit `3`)
  - `tests/fail_memory/` (2 files — expect exit `4`)
  - `tests/fail_verdict/` (1 file — `--test-tamper-ir`, expect exit `5`, no `.s` emitted)
- **Goal:** Verify `./build.sh build && ./build.sh test` passes in WSL Ubuntu, `readelf -d` confirms zero `libc`/dynamic dependencies on `build/assay0` and compiled user binaries, and folder audit confirms **max 5 files per folder**.
- **Done when:** All automated and manual checks pass and v0.1 is cleanly committed.

---

## Assay v0.2 — Self-Hosting (Future)
- [ ] Add fixed `i64`/`u8` arrays to `stage0`
- [ ] Add user-callable Linux file I/O syscalls (`open`, `read`, `write`, `close`) + `argv`
- [ ] Add bitwise ops (`&`, `|`, `^`, `~`, `<<`, `>>`) if needed for FNV-1a hashing
- [ ] Rewrite compiler in **Assay (`.asy`)** under `compiler/` (same max-5-files/folder layout)
- [ ] Compile `compiler/` with `assay0` → `assay1`; compile with `assay1` → `assay2`
- [ ] Verify `assay1` == `assay2` byte-for-byte
- [ ] Archive or delete `stage0/` (keep backup seed binary in `bootstrap/`)

---

## Assay v0.3+ — Research Expansion (Future)
- [ ] `structs`, strings/slices (`ptr + len`), pointers (optional)
- [ ] Heap (`alloc`/`free`) via `mmap` + leak, double-free, use-after-free & bounds checks in `memory_checker`
- [ ] Replace fixed `.bss` arenas in `core/memory.asy` with dynamic `mmap`
- [ ] Swap `core/hash.asy` from FNV-1a to SHA-256 (if cryptographic integrity is needed)
- [ ] Support 7+ function parameters on stack (System V ABI)
- [ ] Optimizer pass placed **before** `FINAL VERDICT CHECKER`
- [ ] Optional `backend/codegen_arm64.asy` and/or direct raw ELF64 backend

---

## Permanent Rules (Apply to Every Stage)
- Zero C, C++, Python, Rust, Go, LLVM, or `libc`
- Linux `x86_64` only in v0.1 (`as` + `ld`)
- **Max 5 files per folder**
- One-way stage boundaries (no checker mutates an earlier stage's output)
- 2-line register contract comment above every Assembly routine
- Update this file (`[x]`) and commit after each completed stage
