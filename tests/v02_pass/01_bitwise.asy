// EXPECT_EXIT: 0
// EXPECT_OUT: 8
// EXPECT_OUT: 14
// EXPECT_OUT: 6
// EXPECT_OUT: -1
// EXPECT_OUT: 16
// EXPECT_OUT: 8
// EXPECT_OUT: 15
// EXPECT_OUT: 3
// EXPECT_OUT: 8
// EXPECT_OUT: 255

function main(): i64 {
    var a: i64 = 12;
    var b: i64 = 10;
    write(a & b);
    write(a | b);
    write(a ^ b);
    write(~0);
    write(1 << 4);
    write(64 >> 3);

    var neg: i64 = -1;
    write(neg >> 60);

    write(1 | 2 & 0 ^ 3);
    write(1 << 2 + 1);

    var z: u8 = 0;
    var n: u8 = ~z;
    if (n == 255) {
        write(255);
    } else {
        write(0);
    }
    return 0;
}
