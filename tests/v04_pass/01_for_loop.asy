function main(): i64 {
    // 1. Basic for loop: sum 0..4 = 10
    var sum: i64 = 0;
    for (var i: i64 = 0; i < 5; i = i + 1) {
        sum = sum + i;
    }

    // 2. Continue + break: sum odd numbers < 10 (1 + 3 + 5 + 7 = 16, stop at 8)
    var odd_sum: i64 = 0;
    for (var j: i64 = 0; j < 10; j = j + 1) {
        if ((j % 2) == 0) {
            continue;
        }
        if (j > 8) {
            break;
        }
        odd_sum = odd_sum + j;
    }

    // 3. Nested for loop: 3 * 4 = 12 iterations
    var count: i64 = 0;
    for (var r: i64 = 0; r < 3; r = r + 1) {
        for (var c: i64 = 0; c < 4; c = c + 1) {
            count = count + 1;
        }
    }

    if (sum == 10 && odd_sum == 16 && count == 12) {
        return 0;
    }
    return 1;
}
