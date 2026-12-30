#!/bin/bash
set -euo pipefail
export LC_ALL=C
ulimit -c 0
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_touch/,$ ${rule}" worker/cf_touch.c > "$p.c"
    diff -U0 worker/cf_touch.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/touch/replay.c -o "$p"
    # A mutant can turn an invalid large count into a write beyond this fixture.
    # Replay just the named, independently initialized witness for each mutation.
    sed -n "${row}p" tests/touch/events.txt > "$p.in"
    test "$(wc -l < "$p.in")" = 1
    awk 'NF!=2 || $1>3 {exit 1}' "$p.in"
    "$p" < "$p.in" > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 1
    local expected actual
    expected=$(sed -n "${row}p" tests/touch/expected.txt)
    actual=$(cat "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject skip-first 's/uint32_t i = 0/uint32_t i = 1/' 2
reject repeat-head 's/p\[i \* 4096u\]/p[0]/' 3
reject reject-maximum 's/tag > 255u/tag >= 255u/' 3
reject truncate 's/tag > 255u/tag > 256u/' 5
reject wrong-count 's/return pages;/return pages - 1;/' 4
