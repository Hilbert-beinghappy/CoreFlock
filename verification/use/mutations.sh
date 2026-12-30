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
# The two seeded controls both stop the replay before its first output.
# Observe the actual slot and verdict on every call, including that pair.
cat > "$work/trace.c" <<'EOF'
#include "cf_use.h"
#include <inttypes.h>
#include <stdio.h>
static uint32_t traced_use(struct cf_slot s, uint32_t slot, uint32_t owner,
                           uint32_t revision, uint32_t now, struct cf_evidence e)
{
    const uint32_t code = cf_use(s, slot, owner, revision, now, e);
    fprintf(stderr, "%" PRIu32 " %" PRIu32 "\n", slot, code);
    return code;
}
#define cf_use traced_use
#include "tests/use/replay.c"
EOF
sha256sum "$work/trace.c" "$out/compiler" > "$out/evidence"
run() {
    local base=$1 code=$2 row=$3 rc=0
    local binary="$work/${base##*/}.replay"
    test ! -e "$binary"
    local cmd=(gcc-13 -std=c17 -pedantic-errors -Wall -Wextra -Werror -O2 -Iinclude -I.
               "$code" src/cf_slot.c "$work/trace.c" -o "$binary")
    printf '%q ' "${cmd[@]}" > "$base.command"
    "${cmd[@]}"
    test -f "$binary" && test -s "$binary" && test -x "$binary" || exit 1
    head -n "$row" "$events" > "$base.events"
    timeout 10s "$binary" < "$base.events" > "$base.out" 2> "$base.err" || rc=$?
    echo "$rc" > "$base.exit"
    sha256sum "$code" "$binary" "$base".{command,events,exit,out,err} >> "$out/evidence"
}
run "$out/clean" "$src" 40
test "$(cat "$out/clean.exit")" = 0
diff -u "$oracle" "$out/clean.out"
printf '0 6\n1 1\n' > "$out/clean.trace"
paste "$events" "$oracle" | awk 'NF!=29 {exit 1} {print $5, $17} END {if(NR!=40)exit 1}' >> "$out/clean.trace"
diff -u "$out/clean.trace" "$out/clean.err"

control() {
    local name=$1 row=$2 edit=$3 wrong=$4 rc=0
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
        if [[ $name == expired-retention ]]; then
            printf '0 %s\n' "$wrong" > "$base.predicted"
        else
            printf '0 6\n1 %s\n' "$wrong" > "$base.predicted"
        fi
        echo 'missed reclamation or cold retention check failed' >> "$base.predicted"
    else
        head -n "$((row-1))" "$oracle" | diff -u - "$base.out"
        head -n "$((row+1))" "$out/clean.trace" > "$base.predicted"
        awk -v n="$row" -v wrong="$wrong" 'NR==n {print $5, wrong}' "$events" >> "$base.predicted"
        echo "invalid decision or write failure at row $row" >> "$base.predicted"
    fi
    diff -u "$base.predicted" "$base.err"
    sha256sum "$base".{patch,predicted} >> "$out/evidence"
    echo "Caught $name at row $row with verdict $wrong (0 denotes the seeded pair)"
    echo "CONTROL $name"
}

control expired-retention 0 's/return CF_END_USE;/return CF_KEEP;/' 1
control cold-eviction 0 's/return CF_KEEP;/return CF_END_USE;/' 6
control false-cache 3 's/e.holder == 1/e.holder != 0/' 1
control missing-grant 5 's/e.grant == 1 && //' 1
control deadline 7 's/now < e.until/now <= e.until/' 1
control uncertain 13 's/return CF_UNKNOWN_USE;/return CF_KEEP;/' 1
control wrong-size 16 's/e.used != s.used || //' 1
control wrong-slot 19 's/e.slot != slot || //' 6
control wrong-owner 20 's/ || e.owner != owner//' 6
control stale-generation 21 's/e.gen != s.gen || //' 6
control stale-revision 22 's/e.revision != revision/e.revision > revision/' 6
sha256sum --strict -c "$out/inputs"
sha256sum "$out/evidence"
echo "COMPLETE mutations use"
