#!/bin/bash
set -euo pipefail
export LC_ALL=C
test "$(gcc-13 -dumpfullversion)" = 13.3.0
test "$(clang-18 -dumpversion)" = 18.1.3
sources=(worker/cf_{pair,hello,octets,service,pace,chunk,receipt}.c worker/resident.c tests/duplex/peer.c)
common=(-std=c17 -pthread -DCF_RESIDENT_TEST -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow
        -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common -Iworker -Itests/duplex)
mkdir -p duplex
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
        dest=duplex/$cc-$mode
        "${args[@]}" "${common[@]}" "${flags[@]}" "${sources[@]}" -o "$dest"
        readelf -hW "$dest" > "$dest.elf"
        grep -Eq "Machine: +$machine$" "$dest.elf"
        sha256sum "$dest"
        "$dest"
        "${args[@]}" "${common[@]}" "${flags[@]}" worker/cf_{octets,service,pace,chunk,receipt}.c tests/duplex/live.c -o "$dest-live"
        "$dest-live" > "$dest.binding"
        cmp tests/duplex/live.txt "$dest.binding"
        "${args[@]}" "${common[@]}" "${flags[@]}" worker/cf_{pair,hello,octets,service,pace,chunk,receipt}.c worker/resident.c tests/duplex/replay.c -o "$dest-replay"
        "$dest-replay" > "$dest.trace" 2> "$dest.err"
        test ! -s "$dest.err"
        cmp tests/duplex/expected.txt "$dest.trace"
        if [[ $machine = AArch64 ]]; then
            echo "PASS ARM64 $cc $mode duplex"
        else
            echo "PASS AMD64 $cc $mode duplex"
        fi
    done
done
