#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# E04 on A. Only derived C files in the private container tmpfs are changed.
set -euo pipefail
export LC_ALL=C
work=$(mktemp -d /tmp/bytes-controls.XXXXXXXX)
out=$(mktemp -d bytes-controls.XXXXXXXX)
echo "Bytes mutation evidence: $out"
tool=/work/cbmc-6.11.0-a01/cbmc
core=src/cf_bytes.c
harness=verification/bytes/bounded.c
limit=(timeout --kill-after=3s 90s)
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
    sha256sum --strict -c -
"${limit[@]}" "$tool" --version | tee "$out/version" | grep -E '^6\.11\.0([[:space:]]|$)'
sha256sum "$tool" "$core" include/cf_{slot,bytes}.h "$harness" verification/bytes/mutations.sh > "$out/inputs"
options=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 5
         -I include --function bytes_step --all-properties --trace --unwinding-assertions
         --bounds-check --pointer-check --pointer-primitive-check --pointer-overflow-check
         --signed-overflow-check --unsigned-overflow-check --conversion-check
         --memory-leak-check --memory-cleanup-check)

# Check the payload on a *model* refusal even when the mutant returns 1.
# Retain the original return-based frame and all memory safety obligations.
sed '/"frame\.refusal");$/a\
    __CPROVER_assert(read || write || erase || same(p, before), "frame.denied-bytes");' \
    "$harness" > "$work/check.c"
test "$(grep -c '"frame.denied-bytes"' "$work/check.c")" = 1
printf '%s\n' bytes.decision bytes.left bytes.right bytes.readback-neighbors bytes.readback \
    frame.refusal frame.denied-bytes frame.read frame.write0 frame.write1 frame.write2 \
    frame.write3 frame.erase | sort > "$out/properties"
sha256sum "$work/check.c" "$out/properties" "$out/version" > "$out/evidence"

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
    local cmd=("${limit[@]}" "$tool" "${options[@]}" "$src" "$work/check.c")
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
    awk '/^\[bytes_step\.assertion\.[0-9]+\] .*: (SUCCESS|FAILURE)$/ {
        key=$(NF-1); sub(/:$/, "", key); print key, $NF
    }' "$base.log" | sort > "$base.status"
    cut -d ' ' -f 1 "$base.status" | diff -u "$out/properties" -
    awk '$2=="FAILURE"{print $1}' "$base.status" > "$base.actual"
    diff -u "$base.expected" "$base.actual"
    sha256sum "$src" "$base".{command,log,exit,expected,status,actual} >> "$out/evidence"
    echo "Bytes $name (exit=$rc, failures=$#) $*"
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
control retained-padding 's/^        p->b3 = 0;$/        if (s.used != 3) p->b3 = 0;/' \
    frame.erase
control read-past-used 's/index >= s\.used/(index > s.used || (index == s.used \&\& k != CF_READ))/' \
    bytes.decision bytes.readback
control write-past-used 's/index >= s\.used/(index > s.used || (index == s.used \&\& k != CF_WRITE))/' \
    bytes.decision frame.denied-bytes
control missing-sequence 's/ || seq != s\.seq//' \
    bytes.decision bytes.readback frame.denied-bytes
control missing-generation 's/gen != s\.gen || //' \
    bytes.decision bytes.readback frame.denied-bytes
control early-wipe 's/s\.phase != CF_DRAIN/(s.phase != CF_DRAIN \&\& s.phase != CF_WAIT)/' \
    bytes.decision frame.denied-bytes
control isolated-wipe 's/s\.phase != CF_DRAIN/(s.phase != CF_DRAIN \&\& s.phase != CF_ISOLATED)/' \
    bytes.decision frame.denied-bytes
control refusal-readback 's/seq != s\.seq) return 0u;/seq != s.seq) { *readback = 0u; return 0u; }/' \
    bytes.readback frame.refusal
control wrong-lane 's/case 1: p->b1 =/case 1: p->b0 =/' frame.write1
# bytes_step always selects the center of a three-element array.
control adjacent-wipe 's/^        p->b3 = 0;$/& p[1].b0 = 0;/' bytes.right
sha256sum --strict -c "$out/inputs"
sha256sum "$out/evidence"
echo "COMPLETE mutations bytes"
