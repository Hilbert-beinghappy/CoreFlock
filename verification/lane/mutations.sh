#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_lane/,$ ${rule}" worker/cf_lane.c > "$p.c"
    diff -U0 worker/cf_lane.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/lane/replay.c -o "$p"
    "$p" < tests/lane/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 17
    local expected actual
    expected=$(sed -n "${row}p" tests/lane/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject evidence 's/k != 1/k > 1/' 8
reject cleanup 's/c >= t-e/c > t-e/' 7
reject payload 's/16384u/16385u/' 5
reject ready 's/next > e/next >= e/' 3
reject stop 's/r || next/next/' 11
