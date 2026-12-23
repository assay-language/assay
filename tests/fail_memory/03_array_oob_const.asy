// EXPECT_ERR: E305
function main(): i64 {
    var a: array[i64, 3] = [1, 2, 3];
    return a[3];
}
