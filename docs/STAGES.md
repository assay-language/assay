# Assay (`.asy`) — Stage-by-Stage Build Roadmap (v0.3 Frozen Foundation)

**Completed:** Assay **v0.1 (`stage0`)**, **v0.2 (Self-Hosted Compiler)**, and **v0.3 (Frozen Foundation)** are complete, verified (**32/32 tests passing**, `assay2 == assay3` byte-for-byte, zero `libc`, `bootstrap/assay-seed` saved), with Stage-0 archived under `archive/stage0/`.  
**Goal of v0.3:** Lock the bare-minimum low-level foundation so everything built after v0.3 can be written in pure Assay (`.asy`) without touching `x86_64` codegen or Linux syscalls again.

**Status legend:** `[ ]` Pending · `[~]` In Progress · `[x]` Done

---

## v0.3 Bare-Minimum Foundation Stages

### [x] Stage 1 — Buffered File I/O
- **Files:** `compiler/core/io.asy`, `compiler/ir/ir_lower.asy`, `compiler/backend/codegen_x64.asy`, `compiler/checkers/verdict_checker.asy`
- **Task:** Replace 1-byte `file_read`/`file_write` loops with buffered chunk reads/writes so self-hosting builds run in seconds even on WSL `/mnt/c/`.

### [x] Stage 2 — Raise Static Compiler Buffer Caps
- **Files:** `compiler/core/memory.asy`, `compiler/core/io.asy`
- **Task:** Bump fixed compiler buffer limits (especially `source_buf` from 256 KB to 1 MB+) so the compiler has headroom to grow before needing dynamic arenas.

### [x] Stage 3 — Minimal Strings (Locked)
- **Files:** `compiler/frontend/code_checker.asy`, `compiler/checkers/type_checker.asy`, `compiler/ir/ir_lower.asy`, `compiler/checkers/memory_checker.asy`, `compiler/backend/codegen_x64.asy`, `tests/`
- **Task:** Lock the 4 bare-minimum primitives so everything else can be built in pure Assay later:
  1. `"..."` string literals in `.rodata` stored as immutable `(ptr, len)` fat pointers (escapes: `\n`, `\\`, `\"`).
  2. `str_len(s): i64` — `O(1)` byte length from `len`.
  3. `str_byte(s, i): u8` — bounds-checked byte read against `len`.
  4. `str` as a value — usable in `var`/`const`, function parameters, and return values.
  - **Explicitly excluded:** heap allocation, concatenation, mutation, interpolation, and null-termination.

### [x] Stage 4 — File Open by `str` Path
- **Files:** `compiler/frontend/code_checker.asy`, `compiler/checkers/type_checker.asy`, `compiler/ir/ir_lower.asy`, `compiler/backend/codegen_x64.asy`, `tests/`
- **Task:** Allow opening files for reading/writing from a `str` path (in addition to `argv[i]`), so pure Assay programs can open files by name without CLI args.

### [x] Stage 5 — Minimal `mmap` / `munmap` Primitives
- **Files:** `compiler/ir/ir_lower.asy`, `compiler/checkers/verdict_checker.asy`, `compiler/backend/codegen_x64.asy`, `tests/`
- **Task:** Expose bare Linux `mmap`/`munmap` primitives and add them to the Final Verdict syscall allowlist so allocators, growable lists, and compiler arenas can be built in pure Assay on top.

### [x] Stage 6 — v0.3 Frozen Bootstrap & Verification
- **Files:** `build.sh`, `tests/`, `README.md`, `docs/STAGES.md`
- **Task:** Run `./build.sh check-layout`, `./build.sh bootstrap` (`assay2 == assay3` byte-for-byte), `./build.sh test`, and `./build.sh save-seed`.

---

## Post-v0.3 Backends & Tooling

### [x] Linux ARM64 (`aarch64`) Assembly Backend
- **Files:** `compiler/backend/codegen_arm64.asy`, `compiler/main.asy`, `build.sh`, `.github/workflows/ci.yml`
- **Task:** Emit Linux AArch64 `.s` assembly via `--target=arm64`, assemble/link with `aarch64-linux-gnu-as`/`ld`, and verify under `qemu-aarch64` (**13/13** pass tests).

### [x] Direct Linux x86_64 ELF64 Emitter
- **Files:** `compiler/backend/elf64_x64.asy`, `compiler/main.asy`, `build.sh`, `.github/workflows/ci.yml`
- **Task:** Emit standalone static Linux `x86_64` ELF64 executables directly via `--elf64` (zero `as`, zero `ld`, zero `libc`), verified (**13/13** pass tests).

### [x] Direct Linux ARM64 ELF64 Emitter
- **Files:** `compiler/backend/elf64_arm64.asy`, `compiler/main.asy`, `build.sh`, `.github/workflows/ci.yml`
- **Task:** Emit standalone static Linux `aarch64` ELF64 executables directly via `--target=arm64 --elf64` (zero `as`, zero `ld`, zero `libc`), compacted to fit the 256-function compiler cap (245/256), verified under `qemu-aarch64` (**13/13** pass tests).

### [x] Developer Tooling & Seed Tracking
- **Files:** `build.sh`, `.gitignore`, `README.md`, `bootstrap/assay-seed`
- **Task:** Add `./build.sh run <file.asy> [--target=arm64]`, track `bootstrap/assay-seed`, gitignore `archive/`, and verify **71/71** tests across all 4 suites (`test` 32/32, `test-arm64` 13/13, `test-elf64` 13/13, `test-elf64-arm64` 13/13).

---

## Permanent Rules (Apply to Every Stage)
- Zero C, C++, Python, Rust, Go, LLVM, or `libc`
- **Max 5 files per folder** (verified by `./build.sh check-layout`)
- One-way stage boundaries (no checker mutates an earlier stage's output)
- Update this file (`[x]`), run tests, and commit after each completed stage
