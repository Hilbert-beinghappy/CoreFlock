#!/bin/bash
# Three independent single-line controls from the fixed lifetime scenario.
set -euo pipefail
export LC_ALL=C
mkdir lifetime-controls
cc=(gcc-13 -std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow
    -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common -O2 -Iinclude)
check() {
    local name=$1 row=$2 original=$3 edit=$4 rc=0
    local base="lifetime-controls/$name"
    local replay=tests/lifetime/replay.c controller=src/cf_cell.c
    sed "$edit" "$original" > "$base.c"
    diff -U0 "$original" "$base.c" > "$base.patch" || rc=$?
    test "$rc" = 1
    test "$(grep -c '^-[^-]' "$base.patch")" = 1
    test "$(grep -c '^+[^+]' "$base.patch")" = 1
    if [[ $original == "$replay" ]]; then replay=$base.c; else controller=$base.c; fi
    local cmd=("${cc[@]}" "$controller" src/cf_{slot,bytes,use}.c "$replay" -o "$base")
    printf '%q ' "${cmd[@]}" > "$base.command"
    test ! -e "$base"
    "${cmd[@]}"
    test -s "$base" && test -x "$base" || exit 1
    rc=0
    timeout 10s "$base" < tests/lifetime/events.txt > "$base.out" 2> "$base.err" || rc=$?
    echo "$rc" > "$base.exit"
    test "$rc" = 1
    head -n "$((row-1))" tests/lifetime/expected.txt | diff -u - "$base.out"
    echo "invalid transition or write failure at row $row" | diff -u - "$base.err"
    sha256sum "$base" "$base".{c,patch,command,out,err,exit}
    echo "CONTROL $name"
}
check missed-revoke 20 tests/lifetime/replay.c 's/code == CF_END_USE || code == CF_UNKNOWN_USE/code == CF_UNKNOWN_USE/'
check wrong-owner 13 tests/lifetime/replay.c 's/a.owner != p.owner/(a.owner != p.owner \&\& a.op != CF_DATA)/'
check early-return 25 src/cf_cell.c 's/e.index != 0 || (e.kind == CF_CLEARED && c->wiped != 1)/e.index != 0/'
echo 'COMPLETE mutations lifetime'
