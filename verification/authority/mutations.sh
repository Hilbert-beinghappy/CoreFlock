#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_authority/,$ ${rule}" worker/cf_authority.c > "$p.c"
    diff -U0 worker/cf_authority.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/authority/replay.c -o "$p"
    "$p" < tests/authority/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 17
    local expected actual
    expected=$(sed -n "${row}p" tests/authority/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject ordinary 's/7200000/7200001/' 2
reject evidence 's/k == 1/k <= 1/' 3
reject extended 's/21600000/21600001/' 5
reject cleanup 's/!c || //' 8
reject stop 's/r || !c/!c/' 9
