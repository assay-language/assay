// EXPECT_EXIT: 0
// EXPECT_OUT: 12
function main(): i64 {
    var i: i64 = 0;
    var sum: i64 = 0;
    while (i < 10) {
        i = i + 1;
        if (i == 3) {
            continue;
        }
        if (i == 6) {
            break;
        }
        sum = sum + i;
    }
    write(sum);
    return 0;
}
