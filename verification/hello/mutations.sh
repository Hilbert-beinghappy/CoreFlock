#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_hello_ready/,$ ${rule}" worker/cf_hello.c > "$p.c"
    diff -U0 worker/cf_hello.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/hello/replay.c -o "$p"
    "$p" < tests/hello/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 40
    local expected actual
    expected=$(sed -n "${row}p" tests/hello/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject version 's/v\.version != 1/0/' 20
reject lane 's/v\.rx_lane != v\.lane/0/' 23
reject role 's/v\.sender != v\.peer/0/' 24
reject binding 's/v\.rx_binding != v\.binding/0/' 30
reject policy 's/v\.rx_policy != v\.policy/0/' 31
