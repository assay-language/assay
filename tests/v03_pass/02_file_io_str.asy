// EXPECT_EXIT: 0
// EXPECT_OUT: 65
// EXPECT_OUT: 66
// EXPECT_OUT: 67
// EXPECT_OUT: 10
// EXPECT_OUT: 1

function main(): i64 {
    const path: str = "/tmp/assay_v03_stage4.tmp";
    var wfd: i64 = file_open_write_str(path);
    if (wfd < 0) {
        return 1;
    }

    var w1: i64 = file_write(wfd, 65);
    var w2: i64 = file_write(wfd, 66);
    var w3: i64 = file_write(wfd, 67);
    var w4: i64 = file_write(wfd, 10);
    if (w1 < 0 || w2 < 0 || w3 < 0 || w4 < 0) {
        return 2;
    }
    var cw: i64 = file_close(wfd);
    if (cw < 0) {
        return 3;
    }

    var rfd: i64 = file_open_read_str(path);
    if (rfd < 0) {
        return 4;
    }
    write(file_read(rfd));
    write(file_read(rfd));
    write(file_read(rfd));
    write(file_read(rfd));
    var cr: i64 = file_close(rfd);
    if (cr < 0) {
        return 5;
    }

    var bad: i64 = file_open_read_str("");
    if (bad < 0) {
        write(1);
    } else {
        write(0);
    }
    return 0;
}
