// EXPECT_EXIT: 7
// EXPECT_OUT: 21
// EXPECT_OUT: 120
// EXPECT_OUT: 1
// EXPECT_OUT: 0
// EXPECT_OUT: -42
// EXPECT_OUT: 1
function main(): i64 {
    // Forward call with max 6 params
    say_header();
    write(sum6(1, 2, 3, 4, 5, 6));
    write(fact(5));

    // Mutual recursion check
    if (is_even(4)) {
        write(1);
    } else {
        write(0);
    }

    // Zero & negative write
    write(0);
    write(-42);

    // Short-circuit && and || (boom() must NOT run!)
    if (false && boom()) {
        write(999);
    }
    if (true || boom()) {
        write(1);
    }
    return 7;
}

function say_header(): void {
    return;
}

function sum6(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64): i64 {
    return a + b + c + d + e + f;
}

function fact(n: i64): i64 {
    if (n <= 1) {
        return 1;
    }
    return n * fact(n - 1);
}

function is_even(n: i64): bool {
    if (n == 0) {
        return true;
    }
    return is_odd(n - 1);
}

function is_odd(n: i64): bool {
    if (n == 0) {
        return false;
    }
    return is_even(n - 1);
}

function boom(): bool {
    write(999);
    return true;
}
