#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_site_distinct/,$ ${rule}" worker/cf_site.c > "$p.c"
    diff -U0 worker/cf_site.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/site/replay.c -o "$p"
    "$p" < tests/site/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 41
    local expected actual
    expected=$(sed -n "${row}p" tests/site/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject host 's/a\.host == b\.host/0/' 3
reject root 's/a\.root == b\.root/0/' 4
reject engine 's/a\.engine == b\.engine/0/' 5
reject stale 's/b\.seen_epoch != b\.epoch/0/' 33
reject owner 's/a\.trusted != 1/0/' 18
