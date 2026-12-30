#!/bin/bash
set -euo pipefail
export LC_ALL=C
sha256sum --strict -c verification/views/reference.txt
source verification/gates.sh
tool=/work/cbmc-6.11.0-a01/cbmc
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" | sha256sum --strict -c -
timeout 80s "$tool" --c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 7 --unwindset memcmp.0:141 \
    -I include src/cf_bytes.c verification/views/bounded.c --function check_views \
    --all-properties --unwinding-assertions --bounds-check --pointer-check \
    --pointer-primitive-check --pointer-overflow-check --signed-overflow-check \
    --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check \
    > views-check.log 2>&1 || { grep FAILURE views-check.log || tail -20 views-check.log; exit 1; }
grep -Fx 'VERIFICATION SUCCESSFUL' views-check.log
grep 'of .* failed' views-check.log
grep -q 'check_views.assertion.*SUCCESS' views-check.log
for mutation in stale wrong-word duplicate; do
    case $mutation in
        stale) change='s/row\[4\] != b->slot || row\[5\] != b->gen || row\[6\] != b->ver/0/' ;;
        wrong-word) change='s/if (word(\*q) != data)/if (0)/' ;;
        duplicate) change='s/else if (id == b->b)/else if (b->b)/' ;;
    esac
    sed "$change" tests/views/replay.c > "$mutation.c"
    if cmp -s "$mutation.c" tests/views/replay.c; then exit 1; fi
    gcc-13 -std=c17 -Iinclude "$mutation.c" src/cf_bytes.c -o "$mutation"
    "./$mutation" < tests/views/events.txt > actual
    if cmp -s actual tests/views/expected.txt; then exit 1; fi
    echo "REJECTED $mutation"
done
run_gates views
