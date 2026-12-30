#!/bin/bash
set -euo pipefail
export LC_ALL=C CF_REPLAY=1
test "$(gcc-13 -dumpfullversion)" = 13.3.0
test "$(clang-18 -dumpversion)" = 18.1.3
case "$(uname -m)" in
    x86_64) arch=AMD64 ;;
    aarch64) arch=ARM64; export CF_SYSROOT="$PWD/sdk" ;;
    *) exit 64 ;;
esac
for cc in gcc-13 clang-18; do
    for mode in release debug; do
        out="library-$cc-$mode"
        CC="$cc" bash verification/library/build.sh "$out" "$mode"
        test "$(wc -l < "$out/exports")" = 29
        test "$(find "$out" -name '*.out' -type f | wc -l)" = 31
        echo "PASS $arch $cc $mode library"
    done
done
echo 'COMPLETE C library'
