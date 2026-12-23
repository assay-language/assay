// EXPECT_EXIT: 0
// EXPECT_OUT: 1
// EXPECT_OUT: 1
// EXPECT_OUT: 1
// EXPECT_OUT: 1
// EXPECT_OUT: 1

function main(): i64 {
    var fd_r: i64 = file_open_read(99);
    var r1: i64 = 0;
    if (fd_r < 0) { r1 = 1; }
    write(r1);

    var fd_w: i64 = file_open_write(-1);
    var r2: i64 = 0;
    if (fd_w < 0) { r2 = 1; }
    write(r2);

    var b: i64 = file_read(-1);
    var r3: i64 = 0;
    if (b < 0) { r3 = 1; }
    write(r3);

    var w: i64 = file_write(-1, 65);
    var r4: i64 = 0;
    if (w < 0) { r4 = 1; }
    write(r4);

    var c: i64 = file_close(-1);
    var r5: i64 = 0;
    if (c < 0) { r5 = 1; }
    write(r5);
    return 0;
}
