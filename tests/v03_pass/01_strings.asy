// EXPECT_EXIT: 0
// EXPECT_OUT: 5
// EXPECT_OUT: 72
// EXPECT_OUT: 10
// EXPECT_OUT: 34
// EXPECT_OUT: 92
// EXPECT_OUT: 0

function first_byte(s: str): u8 {
    return str_byte(s, 0);
}

function identity(s: str): str {
    return s;
}

function main(): i64 {
    const s: str = "Hi\"\\\n";
    var t: str = identity(s);
    var empty: str = "";

    var n: i64 = str_len(t);
    write(n);

    var b0: u8 = first_byte(t);
    if (b0 == 72) { write(72); } else { write(0); }

    var b4: u8 = str_byte(t, 4);
    if (b4 == 10) { write(10); } else { write(0); }

    var b2: u8 = str_byte(t, 2);
    if (b2 == 34) { write(34); } else { write(0); }

    var b3: u8 = str_byte(t, 3);
    if (b3 == 92) { write(92); } else { write(0); }

    write(str_len(empty));
    return 0;
}
