// EXPECT_ERR: E216
function main(): i64 {
    var a: array[i64, 2] = [1, 2];
    return a[true];
}
