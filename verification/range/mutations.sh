#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# Replay the shortest prefix ending at each expected divergence. Source
# variants and executables live only in the A container's private tmpfs.
set -euo pipefail
export LC_ALL=C
work=$(mktemp -d /tmp/range-controls.XXXXXXXX)
out=$(mktemp -d range-controls.XXXXXXXX)
echo "Range mutation evidence: $out"
core=src/cf_range.c
events=tests/range/events.txt
oracle=tests/range/expected.txt
driver=tests/range/replay.c
cc=(gcc-13 -std=c17 -pedantic-errors -Wall -Wextra -Werror -O2 -I include)
gcc-13 --version > "$out/compiler"
sha256sum "$core" include/cf_range.h "$driver" "$events" "$oracle" verification/range/mutations.sh > "$out/inputs"

replay() {
    local src=$1 base=$2 rows=$3 rc=0
    local binary="$work/${base##*/}.replay"
    test ! -e "$binary"
    local cmd=("${cc[@]}" "$src" "$driver" -o "$binary")
    printf '%q ' "${cmd[@]}" > "$base.command"
    "${cmd[@]}"
    test -f "$binary" && test -s "$binary" && test -x "$binary" || exit 1
    head -n "$rows" "$events" > "$base.events"
    timeout 10s "$binary" < "$base.events" > "$base.actual" 2> "$base.err" || rc=$?
    echo "$rc" > "$base.exit"
    sha256sum "$src" "$binary" "$base".{command,events,actual,err,exit} >> "$out/evidence"
}

test "$(wc -l < "$events")" -eq 72
test "$(wc -l < "$oracle")" -eq 72
replay "$core" "$out/clean" 72
test "$(cat "$out/clean.exit")" = 0
test ! -s "$out/clean.err"
diff -u "$oracle" "$out/clean.actual"

control() {
    local name=$1 row=$2 edit=$3 wrong=$4 rc=0
    local src="$work/$name.c" base="$out/$name"
    sed "$edit" "$core" > "$src"
    diff -u "$core" "$src" > "$base.patch" || rc=$?
    test "$rc" = 1
    test "$(grep -c '^-[^-]' "$base.patch")" = 1
    test "$(grep -c '^+[^+]' "$base.patch")" = 1
    replay "$src" "$base" "$row"

    # Require the *specific* wrong output or the driver's exact rejection.
    # A crash, timeout, earlier difference or unrelated diagnostic fails.
    head -n "$((row - 1))" "$oracle" > "$base.predicted"
    if [[ $wrong == reject ]]; then
        test "$(cat "$base.exit")" = 1
        printf 'invalid result or write failure at row %d\n' "$row" | diff -u - "$base.err"
    else
        test "$(cat "$base.exit")" = 0
        test ! -s "$base.err"
        printf '%s\n' "$wrong" >> "$base.predicted"
    fi
    diff -u "$base.predicted" "$base.actual"
    head -n "$row" "$oracle" > "$base.reference"
    rc=0
    diff -u "$base.reference" "$base.actual" > "$base.diff" || rc=$?
    test "$rc" = 1
    sha256sum "$base".{patch,predicted,reference,diff} >> "$out/evidence"
    echo "Caught $name at row $row (exit=$(cat "$base.exit"), expected mutant result=$wrong)"
    echo "CONTROL $name"
}

control add-refusal-write 5 's/if (y > UINT64_MAX - x) return 0u;/if (y > UINT64_MAX - x) { *out = 0u; return 0u; }/' reject
control mul-wrap 13 's|^    if (y != 0u .*return 0u;$|    /* omitted overflow check */|' '1 0 42 43 44 45 46'
control align-already 19 's/rem == 0u ? 0u : a - rem/a - rem/' '1 18 42 43 44 45 46'
control carve-overlap 35 's/{q, s\.hi}/{q - 1u, s.hi}/' reject
control carve-exact-fit 36 's/n > s\.hi - p/n >= s.hi - p/' '0 41 42 43 44 45 46'
control merge-overlap 57 's/l\.hi != r\.lo/l.hi < r.lo/' '1 0 8 43 44 45 46'
control merge-gap 59 's/l\.hi != r\.lo/l.hi > r.lo/' '1 0 8 43 44 45 46'
sha256sum --strict -c "$out/inputs"
sha256sum "$out/evidence"
echo "COMPLETE mutations range"
