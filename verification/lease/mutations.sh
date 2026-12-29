#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# E04 on A. Keep all mutations and executables in private tmpfs.
set -euo pipefail
export LC_ALL=C
work=$(mktemp -d /tmp/lease-controls.XXXXXXXX)
out=$(mktemp -d lease-controls.XXXXXXXX)
echo "Lease mutation evidence: $out"
core=src/cf_lease.c
events=tests/lease/events.txt
oracle=tests/lease/expected.txt
driver=tests/lease/replay.c
cc=(gcc-13 -std=c17 -pedantic-errors -Wall -Wextra -Werror -O2 -I include -I .)
gcc-13 --version > "$out/compiler"
sha256sum "$core" include/cf_{slot,lease}.h "$driver" "$events" "$oracle" \
    verification/lease/mutations.sh > "$out/inputs"

# Keep all driver checks. Trace the event, return and six state words before
# a failed check can suppress output, including the seeded tests.
cat > "$work/trace.c" <<'EOF'
#include "cf_lease.h"
#include <stdio.h>
static uint32_t traced_step(struct cf_lease *s, struct cf_notice e)
{
    const uint32_t ok = cf_lease_step(s, e);
    fprintf(stderr, "%u %u %u %u %u %u %u %u %u %u %u\n",
            e.kind, e.boot, e.gen, e.evidence, ok, s->mode, s->boot,
            s->slot.phase, s->slot.gen, s->slot.seq, s->slot.used);
    return ok;
}
#define cf_lease_step traced_step
#include "tests/lease/replay.c"
EOF
sha256sum "$work/trace.c" "$out/compiler" > "$out/evidence"

replay() {
    local src=$1 base=$2 rows=$3 rc=0
    local binary="$work/${base##*/}.replay"
    test ! -e "$binary"
    local cmd=("${cc[@]}" "$src" "$work/trace.c" -o "$binary")
    printf '%q ' "${cmd[@]}" > "$base.command"
    "${cmd[@]}"
    test -f "$binary" && test -s "$binary" && test -x "$binary" || exit 1
    head -n "$rows" "$events" > "$base.stdin"
    timeout 10s "$binary" < "$base.stdin" > "$base.stdout" 2> "$base.stderr" || rc=$?
    echo "$rc" > "$base.exit"
    sha256sum "$src" "$binary" "$base".{command,stdin,stdout,stderr,exit} >> "$out/evidence"
}

test "$(wc -l < "$events")" -eq 35
test "$(wc -l < "$oracle")" -eq 35
replay "$core" "$out/clean" 35
test "$(cat "$out/clean.exit")" = 0
diff -u "$oracle" "$out/clean.stdout"
trace="$out/clean.stderr"
awk 'NF!=11 || /[^0-9 ]/ {exit 1} END{if (NR!=68) exit 1}' "$trace"
tail -n 35 "$trace" | cut -d ' ' -f 1-4 | diff -u "$events" -
cut -d ' ' -f 1-7 "$oracle" > "$out/clean.states"
tail -n 35 "$trace" | cut -d ' ' -f 5-11 | diff -u "$out/clean.states" -

control() {
    local name=$1 suite=$2 row=$3 edit=$4 wrong=$5 printed=${6-}
    local src="$work/$name.c" base="$out/$name" rc=0 skip rows=0
    # The pre-commit, post-commit and generation runs have independent seeds.
    case "$suite" in
        pre) skip=0 ;;
        post) skip=15 ;;
        gen) skip=30 ;;
        input) skip=33; rows=$row ;;
        *) return 1 ;;
    esac
    local end=$((skip + row))
    sed "$edit" "$core" > "$src"
    diff -u "$core" "$src" > "$base.patch" || rc=$?
    test "$rc" = 1
    test "$(grep -c '^-[^-]' "$base.patch")" = 1
    test "$(grep -c '^+[^+]' "$base.patch")" = 1
    replay "$src" "$base" "$rows"

    # Check all earlier calls and require the exact wrong state and exit.
    # A generic boundary failure, an earlier mismatch or a crash cannot pass.
    head -n "$((end - 1))" "$trace" > "$base.predicted"
    sed -n "${end}p" "$trace" | cut -d ' ' -f 1-4 | sed "s/$/ $wrong/" >> "$base.predicted"
    head -n "$((rows ? rows - 1 : 0))" "$oracle" > "$base.output"
    if [[ -n $printed ]]; then
        test "$(cat "$base.exit")" = 0
        echo "$printed" >> "$base.output"
    else
        test "$(cat "$base.exit")" = 1
        if ((rows)); then
            echo "invalid transition or write failure at row $row" >> "$base.predicted"
        else
            echo "lease boundary test failed" >> "$base.predicted"
        fi
    fi
    diff -u "$base.predicted" "$base.stderr"
    diff -u "$base.output" "$base.stdout"
    sed -n "$((skip + 1)),${end}p" "$trace" > "$base.reference"
    sed -n "$((skip + 1)),${end}p" "$base.stderr" > "$base.actual"
    cut -d ' ' -f 1-4 "$base.reference" > "$base.events"
    rc=0
    diff -u "$base.reference" "$base.actual" > "$base.diff" || rc=$?
    test "$rc" = 1
    sha256sum "$base".{patch,predicted,output,reference,actual,events,diff} >> "$out/evidence"
    echo "Caught $name at $suite row $row (exit=$(cat "$base.exit"), mutant state=$wrong)"
    echo "CONTROL $name"
}

control stale-boot pre 3 's/e\.boot != s->boot/e.boot > s->boot/' '1 8 4294967295 4 1 1 4'
control stale-gen pre 4 's/e\.gen != s->slot\.gen/e.gen > s->slot.gen/' '1 8 4294967295 4 1 1 4'
control no-evidence pre 5 's/e\.evidence != 1 || //' '1 8 4294967295 4 1 1 4'
control blocked-drain pre 6 's/ && (k < 5 || k > 8)//' '0 7 4294967295 6 1 1 4'
control expired-receipt pre 9 's/e\.evidence != 1/e.evidence > 1/' '1 8 4294967295 4 1 1 4'
control reopen post 12 's/k == 8 ? 184u/k == 8 ? 8u/' '1 0 4294967295 0 1 1 0'
control uncharged gen 1 's/op == CF_RESERVE ? 4u/op == CF_RESERVE ? 0u/' '1 1 1 1 4294967295 0 0'
control wrap gen 3 's/if (op == CF_RESERVE && s->slot\.gen == UINT32_MAX) return 0u;/\/\/ omitted generation guard/' '1 1 1 1 0 0 4'
control unverified input 5 's/case 3: return k == 3/case 3: return k == 4 ? 90u : k == 3/' '1 5 1 2 1 1 4'
control early-free input 6 's/case 6: return CF_WAIT;/case 6: return CF_FREE;/' '1 6 1 0 1 1 0'
control lost-reboot input 15 's/mode == s->mode && k != 9/mode == s->mode/' \
    '0 7 1 6 2 1 4' '0 7 1 6 2 1 4 0 1 0 0 0 0 4'
sha256sum --strict -c "$out/inputs"
sha256sum "$out/evidence"
echo "COMPLETE mutations lease"
