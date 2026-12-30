#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^struct cf_decimal cf_digit/,$ ${rule}" worker/cf_decimal.c > "$p.c"
    diff -U0 worker/cf_decimal.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/decimal/replay.c -o "$p"
    "$p" < tests/decimal/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 26
    local expected actual
    expected=$(sed -n "${row}p" tests/decimal/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject zero 's/d\.value > 0/1/' 12
reject prefix 's/d\.state == 1/d.state >= 1/' 17
reject digit 's/c > 57/c > 58/' 9
reject maximum 's/c > 53/c >= 53/' 22
reject overflow 's/c > 53/c > 54/' 23
