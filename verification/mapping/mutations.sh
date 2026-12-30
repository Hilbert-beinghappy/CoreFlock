#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_check_mapping/,$ ${rule}" worker/cf_mapping.c > "$p.c"
    diff -U0 worker/cf_mapping.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/mapping/replay.c -o "$p"
    "$p" < tests/mapping/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 34
    local expected actual
    expected=$(sed -n "${row}p" tests/mapping/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject missed-byte 's/s->locked != s->need/s->locked > s->need/' 21
reject missed-page 's/s->rss != s->need/s->rss > s->need/' 19
reject stale 's/s->observed != s->epoch/0/' 12
reject file-backed 's/s->file != 0/0/' 24
reject wrong-class 's/s->mode == 0/1/' 3
