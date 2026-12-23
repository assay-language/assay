// Assay v0.2 Self-Hosted Compiler — Stage 12: 64-bit Chained FNV-1a Hash
// Matches docs/STAGE0.md §7:
//   offset basis = 0xcbf29ce484222325
//   prime        = 0x100000001b3 = 1099511628211

function fnv1a_basis(): i64 {
    var hi: i64 = 3421674724;
    var lo: i64 = 2216829733;
    return (hi << 32) | lo;
}

function fnv1a_byte(h: i64, b: i64): i64 {
    var prime: i64 = 1099511628211;
    var x: i64 = h ^ (b & 255);
    return x * prime;
}

function fnv1a_i64(h: i64, val: i64): i64 {
    var cur: i64 = h;
    var i: i64 = 0;
    while (i < 8) {
        cur = fnv1a_byte(cur, (val >> (i * 8)) & 255);
        i = i + 1;
    }
    return cur;
}

function fnv1a_source(h: i64, off: i64, len: i64): i64 {
    var cur: i64 = h;
    var i: i64 = 0;
    while (i < len) {
        var b: u8 = source_buf[off + i];
        var bv: i64 = 0;
        if ((b & 128) != 0) { bv = bv | 128; }
        if ((b & 64) != 0) { bv = bv | 64; }
        if ((b & 32) != 0) { bv = bv | 32; }
        if ((b & 16) != 0) { bv = bv | 16; }
        if ((b & 8) != 0) { bv = bv | 8; }
        if ((b & 4) != 0) { bv = bv | 4; }
        if ((b & 2) != 0) { bv = bv | 2; }
        if ((b & 1) != 0) { bv = bv | 1; }
        cur = fnv1a_byte(cur, bv);
        i = i + 1;
    }
    return cur;
}

function fnv1a_chain_id1(): i64 {
    var h: i64 = fnv1a_basis();
    // Domain tag "CODE_v1"
    h = fnv1a_byte(h, 67);
    h = fnv1a_byte(h, 79);
    h = fnv1a_byte(h, 68);
    h = fnv1a_byte(h, 69);
    h = fnv1a_byte(h, 95);
    h = fnv1a_byte(h, 118);
    h = fnv1a_byte(h, 49);
    h = fnv1a_source(h, 0, g_state[0]);
    var acnt: i64 = g_state[6] * 8;
    var i: i64 = 0;
    while (i < acnt) {
        h = fnv1a_i64(h, ast_buf[i]);
        i = i + 1;
    }
    return h;
}

function fnv1a_chain_id2(id1: i64): i64 {
    var h: i64 = id1;
    // Domain tag "TYPE_v1"
    h = fnv1a_byte(h, 84);
    h = fnv1a_byte(h, 89);
    h = fnv1a_byte(h, 80);
    h = fnv1a_byte(h, 69);
    h = fnv1a_byte(h, 95);
    h = fnv1a_byte(h, 118);
    h = fnv1a_byte(h, 49);
    var tcnt: i64 = g_state[6] * 4;
    var i: i64 = 0;
    while (i < tcnt) {
        h = fnv1a_i64(h, type_buf[i]);
        i = i + 1;
    }
    return h;
}

function fnv1a_chain_id3(id2: i64): i64 {
    var h: i64 = id2;
    // Domain tag "MEM_v1"
    h = fnv1a_byte(h, 77);
    h = fnv1a_byte(h, 69);
    h = fnv1a_byte(h, 77);
    h = fnv1a_byte(h, 95);
    h = fnv1a_byte(h, 118);
    h = fnv1a_byte(h, 49);
    var icnt: i64 = g_state[11] * 4;
    var i: i64 = 0;
    while (i < icnt) {
        h = fnv1a_i64(h, ir_buf[i]);
        i = i + 1;
    }
    var rcnt: i64 = g_state[9] * 8;
    i = 0;
    while (i < rcnt) {
        h = fnv1a_i64(h, mem_report_buf[i]);
        i = i + 1;
    }
    return h;
}
