#!/bin/bash
set -euo pipefail
export LC_ALL=C
test "$(gcc-13 -dumpfullversion)" = 13.3.0
test "$(clang-18 -dumpversion)" = 18.1.3
sources=(worker/cf_{touch,trial,mapping,visit,progress}.c tests/guest/{episode,linux}.c)
common=(-std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow
        -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common -Iworker -Itests/guest)
mkdir -p guest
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
        dest=guest/$cc-$mode
        "${args[@]}" "${common[@]}" "${flags[@]}" "${sources[@]}" -o "$dest"
        readelf -hW "$dest" > "$dest.elf"
        grep -Eq "Machine: +$machine$" "$dest.elf"
        sha256sum "$dest"
        echo "PASS $(uname -m) $cc $mode guest"
    done
done
