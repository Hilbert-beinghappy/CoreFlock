#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_service_step/,$ ${rule}" worker/cf_service.c > "$p.c"
    diff -U0 worker/cf_service.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/service/replay.c -o "$p"
    "$p" < tests/service/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 20
    local expected actual
    expected=$(sed -n "${row}p" tests/service/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject stale 's/v\.observed != v\.ref/0/' 12
reject order 's/v\.event != v\.phase/0/' 10
reject revoked 's/v\.live != 1/0/' 15
reject disconnected 's/v\.data != 1/0/' 14
reject settlement 's/v\.evidence != 1/0/' 16
