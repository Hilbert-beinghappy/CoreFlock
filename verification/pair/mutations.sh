#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_pair_ready/,$ ${rule}" worker/cf_pair.c > "$p.c"
    diff -U0 worker/cf_pair.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/pair/replay.c -o "$p"
    "$p" < tests/pair/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 48
    local expected actual
    expected=$(sed -n "${row}p" tests/pair/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject half-open 's/v\.data_flags != 31/0/' 38
reject reuse 's/v\.ctrl_ref == v\.data_ref/0/' 36
reject stale 's/v\.data_attempt != v\.attempt/0/' 27
reject ignore-stop 's/v\.stop != 0/0/' 13
reject late 's/v\.tick >= v\.expiry/v.tick > v.expiry/' 11
