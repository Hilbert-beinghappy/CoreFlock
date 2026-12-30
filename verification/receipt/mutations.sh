#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_receipt_result/,$ ${rule}" worker/cf_receipt.c > "$p.c"
    diff -U0 worker/cf_receipt.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/receipt/replay.c -o "$p"
    "$p" < tests/receipt/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 32
    local expected actual
    expected=$(sed -n "${row}p" tests/receipt/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject stale 's/v\.completed != v\.ref/0/' 6
reject short 's/v\.count != v\.finish - v\.cursor/0/' 9
reject revoked 's/v\.live != 1/0/' 13
reject source 's/v\.source != 1/0/' 14
reject digest 's/v\.digest == 1/1/' 15
