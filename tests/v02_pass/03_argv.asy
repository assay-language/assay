// EXPECT_EXIT: 0
// EXPECT_OUT: 1
// EXPECT_OUT: 1
// EXPECT_OUT: -1
// EXPECT_OUT: -1
// EXPECT_OUT: -1
// EXPECT_OUT: -1

function main(): i64 {
    var argc: i64 = arg_count();
    write(argc);
    var ok: i64 = 0;
    var len0: i64 = arg_len(0);
    if (len0 > 0 && arg_byte(0, 0) > 0) {
        ok = 1;
    }
    write(ok);
    write(arg_len(-1));
    write(arg_len(argc));
    write(arg_byte(0, -1));
    write(arg_byte(0, len0));
    return 0;
}
