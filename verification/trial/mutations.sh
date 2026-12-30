#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_trial/,$ ${rule}" worker/cf_trial.c > "$p.c"
    diff -U0 worker/cf_trial.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/trial/replay.c -o "$p"
    "$p" < tests/trial/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 40
    local expected actual
    expected=$(sed -n "${row}p" tests/trial/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject release-absent 's/a == CF_MAP \&\& f != 0/0/' 6
reject skip-unlock 's/a == CF_LOCK \&\& f == 0 \&\& c != 0/0/' 19
reject ignore-failure 's/a == CF_UNLOCK || f != 0 || c/a == CF_UNLOCK || c/' 18
reject drop-unmap 's/return CF_UNMAP/return CF_END/' 26
reject stale 's/a >= CF_UNMAP/a == CF_UNMAP/' 33
