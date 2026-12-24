// EXPECT_EXIT: 0
// EXPECT_OUT: 42
// EXPECT_OUT: 28
// EXPECT_OUT: 15
// EXPECT_OUT: 0

var z: array[i64, 8] = [0; 8];
var g: array[i64, 3] = [10, 20, 12];
const c: array[u8, 3] = [5; 3];

function main(): i64 {
    var a: array[i64, 3] = [1, 2, 3];
    var b: array[i64, 4] = [7; 4];

    // Static element-list sum: 10 + 20 + 12 = 42
    write(g[0] + g[1] + g[2]);

    // Local fill sum via loop: 7 * 4 = 28
    var sum: i64 = 0;
    var i: i64 = 0;
    while (i < 4) {
        sum = sum + b[i];
        i = i + 1;
    }
    write(sum);

    // Const u8 array sum + write to local array: (5 + 5 + 5) = 15
    a[1] = 15;
    write(a[1]);
    var t: u8 = c[0] + c[1] + c[2];
    var unused_ok: u8 = t;
    if (unused_ok == 15) {
        write(z[7]);
    }
    return 0;
}
