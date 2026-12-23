// EXPECT_EXIT: 0
// EXPECT_OUT: -1
// EXPECT_OUT: 0
// EXPECT_OUT: 1
function classify(n: i64): i64 {
    if (n < 0) {
        return -1;
    } else if (n == 0) {
        return 0;
    } else {
        return 1;
    }
}

function main(): i64 {
    write(classify(-5));
    write(classify(0));
    write(classify(9));
    return 0;
}
