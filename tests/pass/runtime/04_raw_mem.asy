// EXPECT_EXIT: 0
// EXPECT_OUT: 65
// EXPECT_OUT: 200
// EXPECT_OUT: 123456789012345
// EXPECT_OUT: 0

function main(): i64 {
    // MAP_PRIVATE | MAP_ANONYMOUS = 2 | 32 = 34, PROT_READ | PROT_WRITE = 3
    var p: i64 = mmap(0, 4096, 3, 34, 0 - 1, 0);
    if (p < 0) {
        return 1;
    }

    // u8 store/load (including > 127 to verify zero-extension)
    store_u8(p, 65);
    store_u8(p + 1, 200);
    var b0: u8 = load_u8(p);
    var b1: u8 = load_u8(p + 1);
    if (b0 == 65) { write(65); } else { write(0); }
    if (b1 == 200) { write(200); } else { write(0); }

    // i64 store/load (full 64-bit value)
    store_i64(p + 8, 123456789012345);
    var v: i64 = load_i64(p + 8);
    write(v);

    var rc: i64 = munmap(p, 4096);
    write(rc);
    return 0;
}
