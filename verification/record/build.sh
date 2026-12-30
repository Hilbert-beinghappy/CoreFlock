#!/bin/bash
set -euo pipefail
export LC_ALL=C
test "$(gcc-13 -dumpfullversion)" = 13.3.0
test "$(clang-18 -dumpversion)" = 18.1.3
sources=(worker/cf_{pair,hello,octets}.c tests/record/replay.c)
common=(-std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow
        -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common -Iworker -Itests/record)
mkdir -p record
reject() {
    local want=$1 rc=0
    shift
    "$dest" "$@" > record/rejected || rc=$?
    test "$rc" = "$want"
    test ! -s record/rejected
}
for cc in gcc-13 clang-18; do
    args=("$cc")
    case "$(uname -m)" in
        aarch64)
            args+=(--sysroot="$PWD/sdk" -B"$PWD/sdk/usr/bin/")
            if [[ $cc == clang-18 ]]; then args+=(--gcc-toolchain="$PWD/sdk/usr"); fi
            machine='AArch64' ;;
        x86_64) machine='Advanced Micro Devices X86-64' ;;
        *) exit 1 ;;
    esac
    for mode in debug release; do
        flags=(-O0 -g3)
        if [[ $mode = release ]]; then flags=(-O2 -DNDEBUG); fi
        dest=record/$cc-$mode
        "${args[@]}" "${common[@]}" "${flags[@]}" "${sources[@]}" -o "$dest"
        readelf -hW "$dest" > "$dest.elf"
        grep -Eq "Machine: +$machine$" "$dest.elf"
        sha256sum "$dest"
        "$dest" > "$dest.trace" 2> "$dest.err"
        test ! -s "$dest.err"
        cmp tests/record/expected.txt "$dest.trace"
        for phase in hello ack; do
            for lane in control data; do
                "$dest" emit "$phase" "$lane" 4294967295 > record/input
                test "$(wc -c < record/input)" = 48
                "$dest" verify "$phase" "$lane" 4294967295 < record/input
                reject 1 verify "$phase" "$lane" 1 < record/input
            done
        done
        "$dest" emit hello control 6 > record/input
        reject 1 verify ack control 6 < record/input
        reject 1 verify hello data 6 < record/input
        head -c 47 record/input | reject 1 verify hello control 6
        printf x >> record/input
        reject 1 verify hello control 6 < record/input
        for bad in 0 -1 4294967296 ""; do reject 2 emit hello data "$bad"; done
        if [[ $machine = AArch64 ]]; then
            echo "PASS ARM64 $cc $mode record"
        else
            echo "PASS AMD64 $cc $mode record"
        fi
    done
done
