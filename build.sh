#!/usr/bin/env bash
set -euo pipefail

# Assay v0.2 build, self-hosting bootstrap & test script (Linux x86_64 — pure GNU as + ld, zero libc)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$ROOT_DIR/build"
STAGE0_DIR="$ROOT_DIR/archive/stage0"
SEED_BIN="$ROOT_DIR/bootstrap/assay-seed"
ASSAY0_BIN="$BUILD_DIR/assay0"
BIN="$BUILD_DIR/assay"
MAX_FILES_PER_DIR=5

cmd="${1:-build}"

check_layout() {
    local failed=0
    while IFS= read -r -d '' dir; do
        local count
        count="$(find "$dir" -maxdepth 1 -type f | wc -l | tr -d ' ')"
        if [ "$count" -gt "$MAX_FILES_PER_DIR" ]; then
            echo "LAYOUT ERROR: $dir has $count files (max $MAX_FILES_PER_DIR)" >&2
            failed=1
        fi
    done < <(find "$ROOT_DIR" \
        \( -path "$ROOT_DIR/.git" -o -path "$BUILD_DIR" \) -prune -o \
        -type d -print0)

    if [ "$failed" -ne 0 ]; then
        exit 1
    fi
    echo "layout ok (every folder has <= $MAX_FILES_PER_DIR files)"
}

verify_static() {
    local target="$1"
    if readelf -d "$target" 2>/dev/null | grep -q 'NEEDED'; then
        echo "ERROR: $target must have zero dynamic library dependencies!" >&2
        exit 1
    fi
}

bundle_compiler() {
    local comp_dir="$ROOT_DIR/compiler"
    local out="${1:-$BUILD_DIR/compiler_bundle.asy}"
    if [ ! -d "$comp_dir" ]; then
        echo "compiler/ not found (nothing to bundle)." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$out")"
    mapfile -t srcs < <(find "$comp_dir" -type f -name '*.asy' | sort)
    if [ "${#srcs[@]}" -eq 0 ]; then
        echo "No .asy files found in compiler/" >&2
        exit 1
    fi
    : > "$out"
    for f in "${srcs[@]}"; do
        echo "// --- ${f#"$ROOT_DIR/"} ---" >> "$out"
        cat "$f" >> "$out"
        echo "" >> "$out"
    done
    echo "bundled ${#srcs[@]} file(s) -> $out"
}

build_stage0_fallback() {
    if [ ! -d "$STAGE0_DIR" ]; then
        echo "ERROR: neither bootstrap/assay-seed nor archive/stage0/ found." >&2
        exit 1
    fi

    mapfile -t sources < <(find "$STAGE0_DIR" -type f -name '*.s' | sort)
    if [ "${#sources[@]}" -eq 0 ]; then
        echo "ERROR: no .s files found in archive/stage0/." >&2
        exit 1
    fi

    mkdir -p "$BUILD_DIR/obj"
    local objects=()
    for src in "${sources[@]}"; do
        local rel obj
        rel="${src#"$STAGE0_DIR/"}"
        obj="$BUILD_DIR/obj/${rel%.s}.o"
        mkdir -p "$(dirname "$obj")"
        echo "  AS  archive/stage0/$rel"
        as --64 -o "$obj" "$src"
        objects+=("$obj")
    done

    echo "  LD  build/assay0"
    ld -o "$ASSAY0_BIN" "${objects[@]}"
    verify_static "$ASSAY0_BIN"
    echo "stage0 fallback ok: $ASSAY0_BIN (static, zero libc)"
}

get_seed_compiler() {
    if [ -x "$SEED_BIN" ]; then
        echo "$SEED_BIN"
        return 0
    fi
    build_stage0_fallback >&2
    echo "$ASSAY0_BIN"
}

build_self_hosted() {
    mkdir -p "$BUILD_DIR"
    local seed
    seed="$(get_seed_compiler)"
    local bundle="$BUILD_DIR/compiler_bundle.asy"
    bundle_compiler "$bundle"

    echo "  ASSAY  $bundle -> build/assay.s (using ${seed#"$ROOT_DIR/"})"
    "$seed" "$bundle" "$BUILD_DIR/assay.s" >/dev/null
    as --64 -o "$BUILD_DIR/assay.o" "$BUILD_DIR/assay.s"
    ld -o "$BIN" "$BUILD_DIR/assay.o"
    verify_static "$BIN"
    echo "build ok: $BIN (self-hosted, static, zero libc)"
}

run_bootstrap() {
    mkdir -p "$BUILD_DIR"
    local seed
    seed="$(get_seed_compiler)"
    local bundle="$BUILD_DIR/compiler_bundle.asy"
    bundle_compiler "$bundle"

    echo "=== Stage 1: seed -> build/assay1 ==="
    "$seed" "$bundle" "$BUILD_DIR/assay1.s" >/dev/null
    as --64 -o "$BUILD_DIR/assay1.o" "$BUILD_DIR/assay1.s"
    ld -o "$BUILD_DIR/assay1" "$BUILD_DIR/assay1.o"
    verify_static "$BUILD_DIR/assay1"

    echo "=== Stage 2: assay1 -> build/assay2 ==="
    "$BUILD_DIR/assay1" "$bundle" "$BUILD_DIR/assay2.s" >/dev/null
    as --64 -o "$BUILD_DIR/assay2.o" "$BUILD_DIR/assay2.s"
    ld -o "$BUILD_DIR/assay2" "$BUILD_DIR/assay2.o"
    verify_static "$BUILD_DIR/assay2"

    echo "=== Stage 3: assay2 -> build/assay3 ==="
    "$BUILD_DIR/assay2" "$bundle" "$BUILD_DIR/assay3.s" >/dev/null
    as --64 -o "$BUILD_DIR/assay3.o" "$BUILD_DIR/assay3.s"
    ld -o "$BUILD_DIR/assay3" "$BUILD_DIR/assay3.o"
    verify_static "$BUILD_DIR/assay3"

    cmp "$BUILD_DIR/assay2.s" "$BUILD_DIR/assay3.s"
    echo "assay2.s == assay3.s"
    cmp "$BUILD_DIR/assay2.o" "$BUILD_DIR/assay3.o"
    echo "assay2.o == assay3.o"
    sha256sum "$BUILD_DIR/assay2.s" "$BUILD_DIR/assay3.s" "$BUILD_DIR/assay2.o" "$BUILD_DIR/assay3.o"

    cp "$BUILD_DIR/assay2" "$BIN"
    chmod +x "$BIN"
    echo "bootstrap ok: $BIN (fixed-point verified)"
}

save_seed() {
    if [ ! -x "$BIN" ]; then
        build_self_hosted
    fi
    verify_static "$BIN"
    mkdir -p "$ROOT_DIR/bootstrap"
    cp "$BIN" "$SEED_BIN"
    chmod +x "$SEED_BIN"
    echo "saved seed binary -> bootstrap/assay-seed"
    sha256sum "$SEED_BIN"
}

run_one_pass() {
    local src="$1"
    local name asm bin out exp_rc exp_out rc got_out
    name="$(basename "$src" .asy)"
    asm="$BUILD_DIR/tests/${name}.s"
    bin="$BUILD_DIR/tests/${name}"
    mkdir -p "$BUILD_DIR/tests"

    set +e
    "$BIN" "$src" "$asm" >/dev/null
    rc=$?
    set -e
    if [ "$rc" -ne 0 ]; then
        echo "  FAIL  pass/$name (compiler exited $rc, expected 0)"
        return 1
    fi

    as --64 -o "${bin}.o" "$asm"
    ld -o "$bin" "${bin}.o"

    if readelf -d "$bin" 2>/dev/null | grep -q 'NEEDED'; then
        echo "  FAIL  pass/$name (user binary has dynamic library dependency)"
        return 1
    fi

    exp_rc="$(sed -n 's|^// EXPECT_EXIT:[[:space:]]*\([0-9]*\).*|\1|p' "$src" | head -n 1)"
    exp_rc="${exp_rc:-0}"

    set +e
    got_out="$("$bin")"
    rc=$?
    set -e
    if [ "$rc" -ne "$exp_rc" ]; then
        echo "  FAIL  pass/$name (runtime exit $rc, expected $exp_rc)"
        return 1
    fi

    exp_out="$(sed -n 's|^// EXPECT_OUT:[[:space:]]*\(.*\)|\1|p' "$src" | paste -sd $'\n' - || true)"
    if [ -n "$exp_out" ] && [ "$got_out" != "$exp_out" ]; then
        echo "  FAIL  pass/$name (stdout mismatch)"
        echo "    expected: $exp_out"
        echo "    got:      $got_out"
        return 1
    fi

    echo "  PASS  pass/$name (exit $rc)"
    return 0
}

run_one_fail() {
    local src="$1"
    local exp_rc="$2"
    local extra_flag="${3:-}"
    local rel name asm rc
    rel="${src#"$ROOT_DIR/tests/"}"
    name="$(basename "$src" .asy)"
    asm="$BUILD_DIR/tests/fail_${name}.s"
    mkdir -p "$BUILD_DIR/tests"
    rm -f "$asm"

    set +e
    if [ -n "$extra_flag" ]; then
        "$BIN" "$src" "$asm" "$extra_flag" >/dev/null
    else
        "$BIN" "$src" "$asm" >/dev/null
    fi
    rc=$?
    set -e

    if [ "$rc" -ne "$exp_rc" ]; then
        echo "  FAIL  $rel (compiler exited $rc, expected $exp_rc)"
        return 1
    fi
    if [ -f "$asm" ]; then
        echo "  FAIL  $rel (output file was written despite rejection!)"
        return 1
    fi

    echo "  PASS  $rel (rejected with exit $rc, no output emitted)"
    return 0
}

run_tests() {
    if [ ! -x "$BIN" ]; then
        echo "build/assay not built yet — skipping tests."
        return 0
    fi

    local failed=0
    local f

    for d in "pass" "v02_pass" "v03_pass"; do
        if [ -d "$ROOT_DIR/tests/$d" ]; then
            for f in "$ROOT_DIR/tests/$d"/*.asy; do
                [ -e "$f" ] || continue
                run_one_pass "$f" || failed=1
            done
        fi
    done

    for pair in "fail_code:2" "fail_type:3" "v02_fail_type:3" "fail_memory:4"; do
        local dir="${pair%%:*}"
        local exp="${pair##*:}"
        if [ -d "$ROOT_DIR/tests/$dir" ]; then
            for f in "$ROOT_DIR/tests/$dir"/*.asy; do
                [ -e "$f" ] || continue
                run_one_fail "$f" "$exp" || failed=1
            done
        fi
    done

    if [ -d "$ROOT_DIR/tests/fail_verdict" ]; then
        for f in "$ROOT_DIR/tests/fail_verdict"/*.asy; do
            [ -e "$f" ] || continue
            run_one_fail "$f" 5 "--test-tamper-ir" || failed=1
        done
    fi

    if [ "$failed" -ne 0 ]; then
        echo "TESTS FAILED" >&2
        exit 1
    fi
    echo "all tests passed"
}

run_one_pass_arm64() {
    local src="$1"
    local name asm bin out exp_rc exp_out rc got_out
    name="$(basename "$src" .asy)"
    asm="$BUILD_DIR/tests_arm64/${name}.s"
    bin="$BUILD_DIR/tests_arm64/${name}"
    mkdir -p "$BUILD_DIR/tests_arm64"

    set +e
    "$BIN" "$src" "$asm" --target=arm64 >/dev/null
    rc=$?
    set -e
    if [ "$rc" -ne 0 ]; then
        echo "  FAIL  arm64/$name (compiler exited $rc, expected 0)"
        return 1
    fi

    aarch64-linux-gnu-as -o "${bin}.o" "$asm"
    aarch64-linux-gnu-ld -o "$bin" "${bin}.o"

    if readelf -d "$bin" 2>/dev/null | grep -q 'NEEDED'; then
        echo "  FAIL  arm64/$name (user binary has dynamic library dependency)"
        return 1
    fi

    exp_rc="$(sed -n 's|^// EXPECT_EXIT:[[:space:]]*\([0-9]*\).*|\1|p' "$src" | head -n 1)"
    exp_rc="${exp_rc:-0}"

    set +e
    got_out="$(qemu-aarch64 "$bin")"
    rc=$?
    set -e
    if [ "$rc" -ne "$exp_rc" ]; then
        echo "  FAIL  arm64/$name (runtime exit $rc, expected $exp_rc)"
        return 1
    fi

    exp_out="$(sed -n 's|^// EXPECT_OUT:[[:space:]]*\(.*\)|\1|p' "$src" | paste -sd $'\n' - || true)"
    if [ -n "$exp_out" ] && [ "$got_out" != "$exp_out" ]; then
        echo "  FAIL  arm64/$name (stdout mismatch)"
        echo "    expected: $exp_out"
        echo "    got:      $got_out"
        return 1
    fi

    echo "  PASS  arm64/$name (exit $rc)"
    return 0
}

run_tests_arm64() {
    if [ ! -x "$BIN" ]; then
        echo "build/assay not built yet — run ./build.sh bootstrap first." >&2
        exit 1
    fi

    for tool in aarch64-linux-gnu-as aarch64-linux-gnu-ld qemu-aarch64; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            echo "ERROR: $tool not found (install binutils-aarch64-linux-gnu and qemu-user)." >&2
            exit 1
        fi
    done

    local failed=0
    local f

    for d in "pass" "v02_pass" "v03_pass"; do
        if [ -d "$ROOT_DIR/tests/$d" ]; then
            for f in "$ROOT_DIR/tests/$d"/*.asy; do
                [ -e "$f" ] || continue
                run_one_pass_arm64 "$f" || failed=1
            done
        fi
    done

    if [ "$failed" -ne 0 ]; then
        echo "ARM64 TESTS FAILED" >&2
        exit 1
    fi
    echo "all ARM64 tests passed"
}

case "$cmd" in
    build)
        build_self_hosted
        ;;
    bootstrap)
        run_bootstrap
        ;;
    save-seed)
        save_seed
        ;;
    test)
        run_tests
        ;;
    test-arm64)
        run_tests_arm64
        ;;
    check-layout)
        check_layout
        ;;
    bundle-compiler)
        bundle_compiler "${2:-}"
        ;;
    clean)
        rm -rf "$BUILD_DIR"
        echo "cleaned build/"
        ;;
    *)
        echo "Usage: ./build.sh [build|bootstrap|save-seed|test|test-arm64|check-layout|bundle-compiler|clean]" >&2
        exit 1
        ;;
esac
