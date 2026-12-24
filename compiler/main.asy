// Assay v0.2 Self-Hosted Compiler — Stage 18b: CLI Entry Point
// Parses <input.asy> <output.s> [--dump-ir] [--test-tamper-ir] [--no-color],
// runs all 5 verification stages, prints diagnostics/memory/verdict, and emits .s
// ONLY when g_state[24] (verdict_ok) == 1.

function cli_is_flag_dump_ir(idx: i64): bool {
    if (arg_len(idx) != 9) { return false; }
    return arg_byte(idx, 0) == 45 && arg_byte(idx, 1) == 45 &&
           arg_byte(idx, 2) == 100 && arg_byte(idx, 3) == 117 &&
           arg_byte(idx, 4) == 109 && arg_byte(idx, 5) == 112 &&
           arg_byte(idx, 6) == 45 && arg_byte(idx, 7) == 105 &&
           arg_byte(idx, 8) == 114;
}

function cli_is_flag_tamper(idx: i64): bool {
    if (arg_len(idx) != 16) { return false; }
    return arg_byte(idx, 0) == 45 && arg_byte(idx, 1) == 45 &&
           arg_byte(idx, 2) == 116 && arg_byte(idx, 3) == 101 &&
           arg_byte(idx, 4) == 115 && arg_byte(idx, 5) == 116 &&
           arg_byte(idx, 6) == 45 && arg_byte(idx, 7) == 116 &&
           arg_byte(idx, 8) == 97 && arg_byte(idx, 9) == 109 &&
           arg_byte(idx, 10) == 112 && arg_byte(idx, 11) == 101 &&
           arg_byte(idx, 12) == 114 && arg_byte(idx, 13) == 45 &&
           arg_byte(idx, 14) == 105 && arg_byte(idx, 15) == 114;
}

function cli_is_flag_nocolor(idx: i64): bool {
    if (arg_len(idx) != 10) { return false; }
    return arg_byte(idx, 0) == 45 && arg_byte(idx, 1) == 45 &&
           arg_byte(idx, 2) == 110 && arg_byte(idx, 3) == 111 &&
           arg_byte(idx, 4) == 45 && arg_byte(idx, 5) == 99 &&
           arg_byte(idx, 6) == 111 && arg_byte(idx, 7) == 108 &&
           arg_byte(idx, 8) == 111 && arg_byte(idx, 9) == 114;
}

function cli_is_flag_target_arm64(idx: i64): bool {
    if (arg_len(idx) != 14) { return false; }
    return arg_byte(idx, 0) == 45 && arg_byte(idx, 1) == 45 &&
           arg_byte(idx, 2) == 116 && arg_byte(idx, 3) == 97 &&
           arg_byte(idx, 4) == 114 && arg_byte(idx, 5) == 103 &&
           arg_byte(idx, 6) == 101 && arg_byte(idx, 7) == 116 &&
           arg_byte(idx, 8) == 61 && arg_byte(idx, 9) == 97 &&
           arg_byte(idx, 10) == 114 && arg_byte(idx, 11) == 109 &&
           arg_byte(idx, 12) == 54 && arg_byte(idx, 13) == 52;
}

function cli_is_flag_elf64(idx: i64): bool {
    if (arg_len(idx) != 7) { return false; }
    return arg_byte(idx, 0) == 45 && arg_byte(idx, 1) == 45 &&
           arg_byte(idx, 2) == 101 && arg_byte(idx, 3) == 108 &&
           arg_byte(idx, 4) == 102 && arg_byte(idx, 5) == 54 &&
           arg_byte(idx, 6) == 52;
}

function main(): i64 {
    mem_reset();
    diag_reset();

    var ac: i64 = arg_count();
    var i: i64 = 1;
    var in_idx: i64 = 0 - 1;
    var out_idx: i64 = 0 - 1;

    while (i < ac) {
        if (cli_is_flag_dump_ir(i)) {
            g_state[3] = 1;
        } else {
            if (cli_is_flag_tamper(i)) {
                g_state[4] = 1;
            } else {
                if (cli_is_flag_nocolor(i)) {
                    g_state[34] = 0;
                } else {
                    if (cli_is_flag_target_arm64(i)) {
                        g_state[41] = 1;
                    } else {
                        if (cli_is_flag_elf64(i)) {
                            g_state[42] = 1;
                        } else {
                            if (in_idx < 0) { in_idx = i; }
                            else { if (out_idx < 0) { out_idx = i; } }
                        }
                    }
                }
            }
        }
        i = i + 1;
    }

    if (in_idx < 0 || out_idx < 0) {
        diag_add_error(1, 0, 0, 0, 0);
        diag_print_all();
        return 1;
    }

    g_state[1] = in_idx;
    g_state[2] = out_idx;

    var rd: i64 = io_read_source_file(in_idx);
    if (rd < 0) {
        diag_add_error(2, 0, 0, 0, 0);
        diag_print_all();
        return 1;
    }

    // 5-stage verification pipeline
    var r1: i64 = code_checker_run();
    if (r1 == 0) {
        var r2: i64 = type_checker_run();
        if (r2 == 0) {
            var r3: i64 = ir_lower_run();
            if (r3 == 0) {
                if (g_state[3] != 0) { ir_dump(); }
                var r4: i64 = memory_checker_run();
                if (r4 == 0) {
                    verdict_checker_run();
                }
            }
        }
    }

    diag_print_all();
    if (g_state[22] == 1) {
        diag_print_mem_table();
    }
    diag_print_verdict();

    if (g_state[24] == 1) {
        var cgr: i64 = 0;
        if (g_state[41] == 1) {
            if (g_state[42] == 1) {
                cgr = elf64_arm64_run();
            } else {
                cgr = codegen_arm64_run();
            }
        } else {
            if (g_state[42] == 1) {
                cgr = elf64_x64_run();
            } else {
                cgr = codegen_x64_run();
            }
        }
        if (cgr != 0) {
            diag_print_all();
            return 1;
        }
        var wr: i64 = io_write_asm_file(out_idx);
        if (wr < 0) {
            diag_add_error(2, 0, 0, 0, 0);
            diag_print_all();
            return 1;
        }
        return 0;
    }

    return diag_exit_code();
}
