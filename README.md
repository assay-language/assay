# Assay (`.asy`)

**Assay** is a Linux-only (`x86_64`) verification-first research programming language built with **zero dependency on C, C++, Python, Rust, Go, LLVM, or `libc`**.

Its Stage-0 compiler (`build/assay0`) is written in pure Linux `x86_64` AT&T assembly (assembled and linked with GNU `as` + `ld`), talks directly to the kernel via `syscall`, and refuses to emit code until every stage passes a fail-closed pipeline:

```text
CODE (.asy)
  → 1. CODE CHECKER         (lex, parse, scopes)                  → AST + ID₁
  → 2. TYPE CHECKER         (i64, u8, bool, void, const)          → Type Table + ID₂
  → 3. IR LOWERING          (flat 32-byte instructions)           → IR
  → 4. MEMORY CHECKER       (alloc vs used, unused, recursion)    → Memory Report + ID₃
  → 5. FINAL VERDICT        (verify ID₁→ID₂→ID₃ + IR audit)       → APPROVED / REJECTED
  → 6. CODEGEN              (emit Linux x86_64 .s → as + ld)      → Binary
```

## Example

```text
function add(a: i64, b: i64): i64 {
    return a + b;
}

function main(): i64 {
    const start: i64 = 10;
    var total: i64 = add(start, 5);

    if (total > 10) {
        total = total + 1;
    }

    write(total);
    return 0;
}
```

## Prerequisites
- Linux `x86_64` (native or WSL Ubuntu)
- GNU binutils: `as`, `ld`, `readelf`

## Commands

```bash
chmod +x build.sh
./build.sh check-layout   # verify max 5 files per folder
./build.sh build          # assemble & link build/assay0 (zero libc)
./build.sh test           # run full pass/fail test suite
./build.sh clean          # remove build/
```

Compiler usage (once Stage 8 is complete):

```bash
./build/assay0 program.asy build/program.s [--dump-ir] [--test-tamper-ir]
as --64 -o build/program.o build/program.s
ld -o build/program build/program.o
./build/program
```

## Exit Codes

| Code | Meaning |
| ---: | :--- |
| `0` | `APPROVED` — `.s` output written |
| `1` | Usage / I/O / buffer error |
| `2` | Rejected by `CODE CHECKER` (`E1xx`) |
| `3` | Rejected by `TYPE CHECKER` (`E2xx`) |
| `4` | Rejected by `MEMORY CHECKER` (`E3xx`) |
| `5` | Rejected by `FINAL VERDICT CHECKER` (`E4xx`) |

## Documentation
- [docs/SPEC.md](docs/SPEC.md) — Assay v0.1 language rules, grammar, error catalog, Verdict UI
- [docs/STAGE0.md](docs/STAGE0.md) — Stage-0 Assembly internals, byte layouts, register contracts
- [docs/STAGES.md](docs/STAGES.md) — Stage-by-stage build roadmap & progress tracker
