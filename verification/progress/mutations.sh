#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_progress/,$ ${rule}" worker/cf_progress.c > "$p.c"
    diff -U0 worker/cf_progress.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" worker/cf_visit.c tests/progress/replay.c -o "$p"
    "$p" < tests/progress/events.txt > "$p.out" 2>"$p.err" || test "$?" = 3
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 27
    local expected actual
    expected=$(sed -n "${row}p" tests/progress/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject attempt 's/e.attempt != a/0/' 20
reject replay 's/e.seq != c/0/' 21
reject version 's/e.final_version != 2/0/' 24
reject eviction 's/e.evict == c-n-1/1/' 25
reject check 's/e.verified != 1/0/' 27
