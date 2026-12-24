// Assay v0.2 Self-Hosted Compiler — Stage 12: File I/O & Formatting Helpers
// Uses built-ins: write_byte, file_open_read/write, file_read/write, file_close.
// Operates directly on source_buf, out_asm_buf, and scratch_buf from memory.asy.

function io_put_byte(b: u8): void {
    write_byte(b);
    return;
}

function io_put_nl(): void {
    write_byte(10);
    return;
}

function io_put_space(): void {
    write_byte(32);
    return;
}

function io_put_src_slice(off: i64, len: i64): void {
    var i: i64 = 0;
    while (i < len) {
        write_byte(source_buf[off + i]);
        i = i + 1;
    }
    return;
}

function io_put_u64(val: i64): void {
    if (val == 0) {
        write_byte(48);
        return;
    }
    var n: i64 = val;
    var len: i64 = 0;
    while (n > 0) {
        var digit: i64 = n % 10;
        var ch: u8 = 48;
        if (digit == 1) { ch = 49; }
        if (digit == 2) { ch = 50; }
        if (digit == 3) { ch = 51; }
        if (digit == 4) { ch = 52; }
        if (digit == 5) { ch = 53; }
        if (digit == 6) { ch = 54; }
        if (digit == 7) { ch = 55; }
        if (digit == 8) { ch = 56; }
        if (digit == 9) { ch = 57; }
        scratch_buf[len] = ch;
        len = len + 1;
        n = n / 10;
    }
    while (len > 0) {
        len = len - 1;
        write_byte(scratch_buf[len]);
    }
    return;
}

function io_put_i64(val: i64): void {
    if (val < 0) {
        write_byte(45);
        io_put_u64(0 - val);
        return;
    }
    io_put_u64(val);
    return;
}

function io_hex_digit(nib: i64): u8 {
    if (nib == 0) { return 48; }
    if (nib == 1) { return 49; }
    if (nib == 2) { return 50; }
    if (nib == 3) { return 51; }
    if (nib == 4) { return 52; }
    if (nib == 5) { return 53; }
    if (nib == 6) { return 54; }
    if (nib == 7) { return 55; }
    if (nib == 8) { return 56; }
    if (nib == 9) { return 57; }
    if (nib == 10) { return 97; }
    if (nib == 11) { return 98; }
    if (nib == 12) { return 99; }
    if (nib == 13) { return 100; }
    if (nib == 14) { return 101; }
    return 102;
}

// Prints 0x followed by exactly 16 lowercase hex digits using logical right shift.
function io_put_hex64(val: i64): void {
    write_byte(48);
    write_byte(120);
    var shift: i64 = 60;
    while (shift >= 0) {
        var nib: i64 = (val >> shift) & 15;
        write_byte(io_hex_digit(nib));
        shift = shift - 4;
    }
    return;
}

// Reads argv[arg_idx] into source_buf. Returns source length >= 0, or -1 (open err), -2 (too large).
function io_read_source_file(arg_idx: i64): i64 {
    var fd: i64 = file_open_read(arg_idx);
    if (fd < 0) {
        return 0 - 1;
    }
    var n: i64 = 0;
    while (true) {
        var b: i64 = file_read(fd);
        if (b < 0) {
            break;
        }
        if (n >= 1048576) {
            var c1: i64 = file_close(fd);
            if (c1 < 0) { return 0 - 2; }
            return 0 - 2;
        }
        var ub: u8 = 0;
        var rem: i64 = b & 255;
        var bit: i64 = 128;
        while (bit > 0) {
            if ((rem & bit) != 0) {
                if (bit == 128) { ub = ub | 128; }
                if (bit == 64) { ub = ub | 64; }
                if (bit == 32) { ub = ub | 32; }
                if (bit == 16) { ub = ub | 16; }
                if (bit == 8) { ub = ub | 8; }
                if (bit == 4) { ub = ub | 4; }
                if (bit == 2) { ub = ub | 2; }
                if (bit == 1) { ub = ub | 1; }
            }
            bit = bit >> 1;
        }
        source_buf[n] = ub;
        n = n + 1;
    }
    var c2: i64 = file_close(fd);
    if (c2 < 0) {
        return 0 - 1;
    }
    g_state[0] = n;
    return n;
}

// Writes out_asm_buf[0..out_asm_len) to argv[arg_idx]. Returns 0 on success, -1 on error.
function io_write_asm_file(arg_idx: i64): i64 {
    var fd: i64 = file_open_write(arg_idx);
    if (fd < 0) {
        return 0 - 1;
    }
    var len: i64 = g_state[25];
    var i: i64 = 0;
    while (i < len) {
        var b: u8 = out_asm_buf[i];
        var bv: i64 = 0;
        if ((b & 128) != 0) { bv = bv | 128; }
        if ((b & 64) != 0) { bv = bv | 64; }
        if ((b & 32) != 0) { bv = bv | 32; }
        if ((b & 16) != 0) { bv = bv | 16; }
        if ((b & 8) != 0) { bv = bv | 8; }
        if ((b & 4) != 0) { bv = bv | 4; }
        if ((b & 2) != 0) { bv = bv | 2; }
        if ((b & 1) != 0) { bv = bv | 1; }
        var wr: i64 = file_write(fd, bv);
        if (wr < 0) {
            var c1: i64 = file_close(fd);
            if (c1 < 0) { return 0 - 1; }
            return 0 - 1;
        }
        i = i + 1;
    }
    var c2: i64 = file_close(fd);
    if (c2 < 0) {
        return 0 - 1;
    }
    return 0;
}

function asm_emit_byte(b: u8): bool {
    var pos: i64 = g_state[25];
    if (pos >= 8388608) {
        return false;
    }
    out_asm_buf[pos] = b;
    g_state[25] = pos + 1;
    return true;
}

function asm_emit_i64(val: i64): bool {
    if (val < 0) {
        if (!asm_emit_byte(45)) { return false; }
        return asm_emit_i64(0 - val);
    }
    if (val == 0) {
        return asm_emit_byte(48);
    }
    var n: i64 = val;
    var len: i64 = 0;
    while (n > 0) {
        var digit: i64 = n % 10;
        var ch: u8 = 48;
        if (digit == 1) { ch = 49; }
        if (digit == 2) { ch = 50; }
        if (digit == 3) { ch = 51; }
        if (digit == 4) { ch = 52; }
        if (digit == 5) { ch = 53; }
        if (digit == 6) { ch = 54; }
        if (digit == 7) { ch = 55; }
        if (digit == 8) { ch = 56; }
        if (digit == 9) { ch = 57; }
        scratch_buf[len] = ch;
        len = len + 1;
        n = n / 10;
    }
    while (len > 0) {
        len = len - 1;
        if (!asm_emit_byte(scratch_buf[len])) { return false; }
    }
    return true;
}
