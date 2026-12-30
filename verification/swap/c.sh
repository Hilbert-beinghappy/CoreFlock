#!/bin/bash
set -euo pipefail
export LC_ALL=C
sha256sum --strict -c verification/swap/reference.txt
source verification/gates.sh
tool=/work/cbmc-6.11.0-a01/cbmc
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" | sha256sum --strict -c -
timeout 80s "$tool" --c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 7 --unwindset memcmp.0:69 \
    -I include src/cf_bytes.c verification/swap/bounded.c --function check_swap \
    --all-properties --unwinding-assertions --bounds-check --pointer-check \
    --pointer-primitive-check --pointer-overflow-check --signed-overflow-check \
    --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check \
    > swap-check.log 2>&1 || { grep FAILURE swap-check.log || tail -20 swap-check.log; exit 1; }
grep -Fx 'VERIFICATION SUCCESSFUL' swap-check.log
grep 'of .* failed' swap-check.log
grep -q 'check_swap.assertion.*SUCCESS' swap-check.log
run_gates swap
for build in gcc-13-debug gcc-13-release clang-18-debug clang-18-release; do
    "runtime/$build" probe < tests/swap/events.txt > matrix 2> matrix.err
    test ! -s matrix.err
    test "$(wc -l < matrix)" = 5984
    sha256sum -c verification/swap/matrix.txt
done
for mutation in early cancel stale; do
    case $mutation in
        early) change='s/case 8:/case 7:/' ;;
        cancel) change='s/p <= 5)/p <= 7)/' ;;
        stale) change='s/ || boot != s->boot//' ;;
    esac
    sed "$change" tests/swap/replay.c > "$mutation.c"
    if cmp -s "$mutation.c" tests/swap/replay.c; then exit 1; fi
    gcc-13 -std=c17 -Iinclude "$mutation.c" src/cf_bytes.c -o "$mutation"
    "./$mutation" probe < tests/swap/events.txt > matrix
    if sha256sum -c verification/swap/matrix.txt > /dev/null 2>&1; then exit 1; fi
    echo "REJECTED $mutation"
done
echo 'COMPLETE swap matrix'
