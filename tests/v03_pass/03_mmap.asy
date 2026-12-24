// EXPECT: 0
// Assay v0.3 Stage 5 test: bare Linux mmap / munmap primitives.
// PROT_READ | PROT_WRITE = 3, MAP_PRIVATE | MAP_ANONYMOUS = 34 (0x22)

function main(): i64 {
    var addr: i64 = mmap(0, 4096, 3, 34, 0 - 1, 0);
    if (addr <= 0) {
        return 1;
    }

    var rc: i64 = munmap(addr, 4096);
    if (rc != 0) {
        return 2;
    }

    // Invalid zero-length mapping must fail with negative errno (-EINVAL).
    var bad: i64 = mmap(0, 0, 3, 34, 0 - 1, 0);
    if (bad >= 0) {
        return 3;
    }

    return 0;
}
