#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_window/,$ ${rule}" worker/cf_window.c > "$p.c"
    diff -U0 worker/cf_window.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/window/replay.c -o "$p"
    "$p" < tests/window/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 23
    local expected actual
    expected=$(sed -n "${row}p" tests/window/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject deadline 's/total <= t/total < t/' 1
reject cleanup 's/|| !l)/)/' 7
reject fill 's/36ULL/35ULL/' 1
reject exchange 's/288ULL/287ULL/' 3
reject stale 's/|| !f ||/||/' 5
