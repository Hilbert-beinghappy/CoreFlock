#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
export LC_ALL=C
out=use-controls
mkdir "$out"
work=$(mktemp -d /tmp/use-controls.XXXXXXXX)
src=src/cf_use.c
events=tests/use/events.txt
oracle=tests/use/expected.txt
sha256sum "$src" "$events" "$oracle" src/cf_slot.c tests/use/replay.c \
    include/cf_{use,slot}.h verification/use/mutations.sh > "$out/inputs"
gcc-13 --version > "$out/compiler"
run() {
    local base=$1 code=$2 row=$3 rc=0
    local cmd=(gcc-13 -std=c17 -pedantic-errors -Wall -Wextra -Werror -O2 -Iinclude
               "$code" src/cf_slot.c tests/use/replay.c -o "$work/replay")
    printf '%q ' "${cmd[@]}" > "$base.command"
    "${cmd[@]}"
    head -n "$row" "$events" > "$base.events"
    timeout 10s "$work/replay" < "$base.events" > "$base.out" 2> "$base.err" || rc=$?
    echo "$rc" > "$base.exit"
    sha256sum "$code" "$work/replay" "$base".{command,events,exit,out,err} >> "$out/evidence"
}
run "$out/clean" "$src" 40
test "$(cat "$out/clean.exit")" = 0
test ! -s "$out/clean.err"
diff -u "$oracle" "$out/clean.out"

control() {
    local name=$1 row=$2 edit=$3 rc=0
    local code="$work/$name.c" base="$out/$name"
    sed "/^uint32_t cf_use(/,\$ { $edit; }" "$src" > "$code"
    diff -u "$src" "$code" > "$base.patch" || rc=$?
    test "$rc" = 1
    test "$(grep -c '^-[^-]' "$base.patch")" = 1
    test "$(grep -c '^+[^+]' "$base.patch")" = 1
    run "$base" "$code" "$row"
    test "$(cat "$base.exit")" = 1
    if ((row == 0)); then
        test ! -s "$base.out"
        echo 'missed reclamation or cold retention check failed' | diff -u - "$base.err"
    else
        head -n "$((row-1))" "$oracle" | diff -u - "$base.out"
        echo "invalid decision or write failure at row $row" | diff -u - "$base.err"
    fi
    echo "Caught $name at row $row (0 denotes the seeded pair)"
}

control expired-retention 0 's/return CF_END_USE;/return CF_KEEP;/'
control cold-eviction 0 's/return CF_KEEP;/return CF_END_USE;/'
control false-cache 3 's/e.holder == 1/e.holder != 0/'
control missing-grant 5 's/e.grant == 1 && //'
control deadline 7 's/now < e.until/now <= e.until/'
control uncertain 13 's/return CF_UNKNOWN_USE;/return CF_KEEP;/'
control wrong-size 16 's/e.used != s.used || //'
control wrong-slot 19 's/e.slot != slot || //'
control wrong-owner 20 's/ || e.owner != owner//'
control stale-generation 21 's/e.gen != s.gen || //'
control stale-revision 22 's/e.revision != revision/e.revision > revision/'
sha256sum --strict -c "$out/inputs"
sha256sum "$out/evidence"
