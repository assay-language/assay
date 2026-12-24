function main(): i64 {
    // 1. Unknown syscall returns -ENOSYS (-38) on both Linux x86_64 and ARM64.
    var bad: i64 = syscall(9999, 0, 0, 0, 0, 0);
    if (bad != (0 - 38)) {
        return 1;
    }

    // 2. Call uname(buf): syscall 63 on x86_64, 160 on ARM64.
    // On ARM64, syscall 63 is read(buf, 0, 0) which safely returns -EBADF (< 0).
    var buf: i64 = mmap(0, 4096, 3, 34, 0 - 1, 0);
    if (buf < 0) {
        return 2;
    }

    var rc: i64 = syscall(63, buf, 0, 0, 0, 0);
    if (rc != 0) {
        rc = syscall(160, buf, 0, 0, 0, 0);
    }
    if (rc != 0) {
        munmap(buf, 4096);
        return 3;
    }

    // 3. utsname.sysname starts with "Linux".
    var ok: bool =
        load_u8(buf + 0) == 76 &&
        load_u8(buf + 1) == 105 &&
        load_u8(buf + 2) == 110 &&
        load_u8(buf + 3) == 117 &&
        load_u8(buf + 4) == 120;

    munmap(buf, 4096);
    if (!ok) {
        return 4;
    }
    return 0;
}
