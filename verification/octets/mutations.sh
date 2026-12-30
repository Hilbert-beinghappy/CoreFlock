#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^struct cf_octets cf_encode32/,$ ${rule}" worker/cf_octets.c > "$p.c"
    diff -U0 worker/cf_octets.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/octets/replay.c -o "$p"
    "$p" < tests/octets/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 16
    local expected actual
    expected=$(sed -n "${row}p" tests/octets/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject first 's/n \/ 16777216u/n \/ 65536u/' 1
reject second 's/n \/ 65536u/n \/ 256u/' 1
reject third 's/n \/ 256u/n \/ 65536u/' 1
reject last 's/n % 256u/n % 2u/' 1
reject order 's/v\.b \* 65536u/v.b * 256u/' 16
