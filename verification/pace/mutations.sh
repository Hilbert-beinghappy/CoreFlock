#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_permit/,$ ${rule}" worker/cf_pace.c > "$p.c"
    diff -U0 worker/cf_pace.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/pace/replay.c -o "$p"
    "$p" < tests/pace/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 22
    local expected actual
    expected=$(sed -n "${row}p" tests/pace/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject late-close 's/tick >= 7200000u/tick > 7200000u/' 17
reject lost-stop 's/stop != 0 || //' 13
reject one-extra-byte 's/<= 16384u/<= 16385u/' 6
reject tick-reuse 's/s->ctrl = tick + 1u/s->ctrl = tick/' 1
reject reopen 's/ || s->data > 7200000u//' 20
