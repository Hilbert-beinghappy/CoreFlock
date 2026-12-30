#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_visit/,$ ${rule}" worker/cf_visit.c > "$p.c"
    diff -U0 worker/cf_visit.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/visit/replay.c -o "$p"
    "$p" < tests/visit/events.txt > "$p.out" 2>"$p.err" || test "$?" = 3
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 42
    local expected actual
    expected=$(sed -n "${row}p" tests/visit/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject stride 's/5u\*i/6u*i/' 6
reject offset 's/7u\*i + 3u/7u*i + 4u/' 13
reject reverse 's/2u\*n - 1u/2u*n - 2u/' 9
reject bound 's/i >= n/i > n/' 36
reject side 's/side > 1/side > 2/' 40
