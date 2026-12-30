#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_decision/,$ ${rule}" worker/cf_decision.c > "$p.c"
    diff -U0 worker/cf_decision.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/decision/replay.c -o "$p"
    "$p" < tests/decision/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 17
    local expected actual
    expected=$(sed -n "${row}p" tests/decision/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject generation 's/g != h || //' 9
reject identity 's/i != j || //' 10
reject skip 's/e > s/e > s+1/' 11
reject query 's/e == s \&\& e != CF_QUERY/e == s/' 8
reject duplicate 's/e == s/e <= s/' 2
