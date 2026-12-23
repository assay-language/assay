// EXPECT_ERR: E218
function main(): i64 {
    const a: array[i64, 2] = [1, 2];
    a[0] = 5;
    return 0;
}
