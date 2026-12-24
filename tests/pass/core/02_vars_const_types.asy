// EXPECT_EXIT: 0
// EXPECT_OUT: 14
// EXPECT_OUT: 20
// EXPECT_OUT: 1
// EXPECT_OUT: 0
function main(): i64 {
    const base: i64 = 10;
    var expr: i64 = 2 + 3 * 4;
    var grouped: i64 = (2 + 3) * 4;
    var small: u8 = 250;
    var ok: bool = small == 250 && base < grouped;
    var nope: bool = !ok;

    write(expr);
    write(grouped);
    if (ok) {
        write(1);
    } else {
        write(99);
    }
    if (nope) {
        write(99);
    } else {
        write(0);
    }
    return 0;
}
