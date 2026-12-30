#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_admit/,$ ${rule}" worker/cf_admission.c > "$p.c"
    diff -U0 worker/cf_admission.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/admission/replay.c -o "$p"
    "$p" < tests/admission/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 40
    local expected actual
    expected=$(sed -n "${row}p" tests/admission/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject expired 's/v\.now >= v\.expiry/v.now > v.expiry/' 10
reject image 's/v\.image != v\.approved/0/' 15
reject mount 's/v\.changes != 0/0/' 16
reject local 's/v\.origin != v\.target/0/' 19
reject derived 's/v\.output > v\.ancestors/0/' 28
reject ceiling 's/v\.bytes > v\.ceiling-v\.used/0/' 22
reject authorized 's/v\.authorized != 1/0/' 26
