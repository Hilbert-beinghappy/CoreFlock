#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# E04 on A. Only derived C files in the private container tmpfs are changed.
set -euo pipefail
export LC_ALL=C
work=$(mktemp -d /tmp/cell-controls.XXXXXXXX)
out=$(mktemp -d cell-controls.XXXXXXXX)
echo "Cell mutation evidence: $out"
tool=/work/cbmc-6.11.0-a01/cbmc
core=src/cf_cell.c
harness=verification/cell/bounded.c
limit=(timeout --kill-after=3s 90s)
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
    sha256sum --strict -c -
"${limit[@]}" "$tool" --version | tee "$out/version" | grep -E '^6\.11\.0([[:space:]]|$)'
sha256sum "$tool" "$core" include/cf_{slot,cell,bytes}.h src/cf_{slot,bytes}.c "$harness" verification/cell/mutations.sh > "$out/inputs"
options=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 6
         -I include -DCHECK_STEP src/cf_{slot,bytes}.c --function cell_step --all-properties --trace --unwinding-assertions
         --bounds-check --pointer-check --pointer-primitive-check --pointer-overflow-check
         --signed-overflow-check --unsigned-overflow-check --conversion-check
         --memory-leak-check --memory-cleanup-check)

printf '%s\n' cell.decision cell.neighbor cell.refusal cell.slot cell.charge cell.no-reuse \
    cell.no-clear cell.receipt cell.reisolate cell.safe cell.payload cell.readback | sort > "$out/properties"
sha256sum "$harness" "$out/properties" "$out/version" > "$out/evidence"

check() {
    local name=$1 src=$2 rc=0 want=0 result=SUCCESSFUL
    local base="$out/$name"
    shift 2
    if (($#)); then
        want=10
        result=FAILED
        printf '%s\n' "$@" | sort > "$base.expected"
    else
        : > "$base.expected"
    fi
    local cmd=("${limit[@]}" "$tool" "${options[@]}" "$src" "$harness")
    printf '%q ' "${cmd[@]}" > "$base.command"
    "${cmd[@]}" > "$base.log" 2>&1 || rc=$?
    echo "$rc" > "$base.exit"
    if ((rc != want)) || ! grep -Fxq "VERIFICATION $result" "$base.log" ||
       ! grep -Eq "^\*\* $# of [1-9][0-9]* failed " "$base.log"; then
        tail -50 "$base.log" >&2
        exit 1
    fi
    # Require all registered properties AND exactly the named failures.
    # An additional pointer, arithmetic or unwinding failure changes the count.
    awk '/^\[cell_step\.assertion\.[0-9]+\] .*: (SUCCESS|FAILURE)$/ {
        key=$(NF-1); sub(/:$/, "", key); print key, $NF
    }' "$base.log" | sort > "$base.status"
    cut -d ' ' -f 1 "$base.status" | diff -u "$out/properties" -
    awk '$2=="FAILURE"{print $1}' "$base.status" > "$base.actual"
    diff -u "$base.expected" "$base.actual"
    sha256sum "$src" "$base".{command,log,exit,expected,status,actual} >> "$out/evidence"
    echo "Cell $name (exit=$rc, failures=$#) $*"
}

control() {
    local name=$1 edit=$2 rc=0
    local src="$work/$name.c" patch="$out/$name.patch"
    shift 2
    test "$#" -gt 0
    sed "$edit" "$core" > "$src"
    diff -u "$core" "$src" > "$patch" || rc=$?
    test "$rc" = 1
    test "$(grep -c '^-[^-]' "$patch")" = 1
    test "$(grep -c '^+[^+]' "$patch")" = 1
    sha256sum "$patch" >> "$out/evidence"
    check "$name" "$src" "$@"
    echo "CONTROL $name"
}

check clean "$core"
control unguarded-clear 's/ || (e.kind == CF_CLEARED && c->wiped != 1)//' \
    cell.decision cell.slot cell.charge cell.no-reuse cell.no-clear cell.safe
control stale-wipe 's/if (ok) c->wiped/if (ok \&\& e.kind != CF_LOST) c->wiped/' \
    cell.receipt cell.reisolate cell.safe
control fabricated-wipe 's/if (ok && e.kind == CF_WIPE)/if (e.kind == CF_WIPE)/' \
    cell.receipt cell.safe cell.refusal
control lost-wipe 's/c->wiped = 1u;/c->wiped = 0u;/' cell.receipt
control refusal-consumes 's/if (ok) c->wiped/c->wiped/' cell.refusal cell.receipt
sha256sum --strict -c "$out/inputs"
sha256sum "$out/evidence"
echo "COMPLETE mutations cell"
