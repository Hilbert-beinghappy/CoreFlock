#!/bin/bash
set -euo pipefail
export LC_ALL=C
mkdir mutations
reject() {
    local name=$1 rule=$2 row=$3 code=0
    local p=mutations/$name
    sed "/^uint32_t cf_chunk_end/,$ ${rule}" worker/cf_chunk.c > "$p.c"
    diff -U0 worker/cf_chunk.c "$p.c" > "$p.diff" || code=$?
    test "$code" = 1
    test "$(grep -c '^-[^-]' "$p.diff")" = 1
    test "$(grep -c '^+[^+]' "$p.diff")" = 1
    gcc-13 -std=c17 -O2 -Iworker "$p.c" tests/chunk/replay.c -o "$p"
    "$p" < tests/chunk/events.txt > "$p.out" 2>"$p.err"
    test ! -s "$p.err"
    test "$(wc -l < "$p.out")" = 40
    local expected actual
    expected=$(sed -n "${row}p" tests/chunk/expected.txt)
    actual=$(sed -n "${row}p" "$p.out")
    test -n "$actual" && test "$actual" != "$expected" || exit 1
    echo "REJECTED $name row $row ($actual instead of $expected)"
}
reject stop 's/v\.live != 1/0/' 25
reject block 's/v\.rx_block != v\.block/0/' 13
reject operation 's/v\.rx_operation != v\.operation/0/' 11
reject gap 's/v\.offset != v\.cursor/0/' 27
reject tail 's/v\.count > v\.total - v\.cursor/0/' 33
