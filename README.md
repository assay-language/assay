# Assay (`.asy`)

**Assay** is a Linux-only (`x86_64`) verification-first research programming language built with **zero dependency on C, C++, Python, Rust, Go, LLVM, or `libc`**.

Assay **v0.3 is self-hosted** with a frozen bare-minimum foundation (buffered file I/O, raised static buffers, immutable `(ptr, len)` `str` literals with `str_len`/`str_byte`, `file_open_*_str`, and bare `mmap`/`munmap`): its compiler (`compiler/`) is written in Assay `.asy`, compiles itself to a byte-for-byte fixed point (`assay2.s == assay3.s` and `assay2.o == assay3.o`), talks directly to Linux via `syscall`, and refuses to emit code until every stage passes a fail-closed pipeline:

```text
CODE (.asy)
  → 1. CODE CHECKER         (lex, parse, scopes)                       → AST + ID₁
  → 2. TYPE CHECKER         (i64, u8, bool, void, str, array, bitwise) → Type Table + ID₂
  → 3. IR LOWERING          (flat 32-byte instructions)           → IR
  → 4. MEMORY CHECKER       (alloc vs used, unused, recursion)    → Memory Report + ID₃
  → 5. FINAL VERDICT        (verify ID₁→ID₂→ID₃ + IR audit)       → APPROVED / REJECTED
  → 6. CODEGEN              (emit Linux x86_64 .s → as + ld)      → Binary
```

The original pure-Assembly Stage-0 bootstrap compiler is preserved in `archive/stage0/` as a reproducible fallback.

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
./build.sh check-layout     # verify max 5 files per folder
./build.sh build            # build self-hosted build/assay (uses bootstrap/assay-seed or archive/stage0/)
./build.sh bootstrap        # prove 3-stage self-hosting (assay2 == assay3 byte-for-byte)
./build.sh save-seed        # copy verified build/assay to bootstrap/assay-seed
./build.sh test             # run full 32-test pass/fail suite with build/assay
./build.sh clean            # remove build/
```

## Running an Assay Program

```bash
./build/assay program.asy /tmp/program.s [--dump-ir] [--test-tamper-ir] [--no-color]
as --64 -o /tmp/program.o /tmp/program.s && ld -o /tmp/program /tmp/program.o
/tmp/program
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
- [docs/SPEC.md](docs/SPEC.md) — Assay language rules, grammar, error catalog, Verdict UI
- [docs/STAGE0.md](docs/STAGE0.md) — Archived Stage-0 Assembly internals, byte layouts, register contracts
- [docs/STAGES.md](docs/STAGES.md) — Stage-by-stage build roadmap & progress tracker
