#!/bin/bash
set -euo pipefail
mkdir mutants
reject() {
    local name=$1 rule=$2 rc=0
    local bin=mutants/$name
    sed "$rule" worker/resident.c > "$bin.c"
    diff -U0 worker/resident.c "$bin.c" > "$bin.diff" || rc=$?
    test "$rc" = 1
    test "$(grep -c '^-[^-]' "$bin.diff")" = 1
    test "$(grep -c '^+[^+]' "$bin.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker -DCF_RESIDENT_TEST worker/cf_{service,octets}.c "$bin.c" tests/resident/replay.c -o "$bin"
    rc=0
    timeout 5s "$bin" > "$bin.out" 2> "$bin.err" || rc=$?
    test "$rc" = 1
    test ! -s "$bin.err"
    cmp tests/resident/expected.txt "$bin.out"
    echo "REJECTED resident $name"
}
reject reuse 's/phase,ticket,m,1/phase,cf_decode32(m.ticket),m,1/'
reject owner 's/p\[0\]\.revents || //'
reject control 's/p\[1\]\.revents || //'
reject data 's/p\[2\]\.revents ||/0 ||/'
