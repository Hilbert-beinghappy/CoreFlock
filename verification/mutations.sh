#!/bin/bash
# E04 negative controls. The original source and the normal two-slot harness
# stay untouched. A tool failure or an unrelated counterexample is not a hit.
set -euo pipefail
export LC_ALL=C
tool=/work/cbmc-6.11.0-a01/cbmc
core=src/cf_slot.c
harness=verification/bounded.c
mkdir mutations
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
    sha256sum --strict -c -
"$tool" --version | tee mutations/version | grep -E '^6\.11\.0([[:space:]]|$)'
sha256sum "$tool" "$core" include/cf_slot.h "$harness" verification/mutations.sh > mutations/inputs
options=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 5
         -I include -DCHECK_STEP --function slot_step --all-properties --trace
         --unwinding-assertions --bounds-check --pointer-check --pointer-primitive-check
         --pointer-overflow-check --signed-overflow-check --unsigned-overflow-check
         --conversion-check --memory-leak-check --memory-cleanup-check)

replace_one() {
    local src=$1 dst=$2 expr=$3 rc=0
    sed "$expr" "$src" > "$dst"
    diff -u "$src" "$dst" > "$dst.diff" || rc=$?
    if (( rc != 1 )) || [[ $(grep -c '^-[^-]' "$dst.diff") != 1 ||
                           $(grep -c '^+[^+]' "$dst.diff") != 1 ]]; then
        echo "Expected exactly one changed line in $dst" >&2
        exit 1
    fi
}

control() {
    local name=$1 edit=$2 testfile=$harness rc=0
    local base="mutations/$name"
    shift 2
    replace_one "$core" "$base.c" "$edit"
    if [[ $name == adjacent ]]; then
        # Only this mutant writes s[1]. Point s at the left slot to keep
        # the byte in the array and isolate the frame assertion.
        testfile=mutations/left.c
        replace_one "$harness" "$testfile" \
            's/^    const uint32_t index = selector \& 1u;$/& __CPROVER_assume(index == 0u);/'
    fi
    printf '%s\n' "$@" | sort > "$base.expected"
    printf '%q ' "$tool" "${options[@]}" "$base.c" "$testfile" > "$base.command"
    "$tool" "${options[@]}" "$base.c" "$testfile" > "$base.log" 2>&1 || rc=$?
    echo "$rc" > "$base.exit"
    if (( rc != 10 )) || ! grep -Fxq 'VERIFICATION FAILED' "$base.log" ||
       ! grep -Eq "^\\*\\* $# of [1-9][0-9]* failed " "$base.log"; then
        echo "Unexpected CBMC result for $name (exit=$rc)" >&2
        tail -50 "$base.log" >&2
        exit 1
    fi
    awk '/^\[slot_step\.assertion\.[0-9]+\] .*: FAILURE$/ {
        key=$(NF-1); sub(/:$/, "", key); print key
    }' "$base.log" | sort > "$base.actual"
    diff -u "$base.expected" "$base.actual"
    sha256sum "$base.c" "$testfile" "$base.log" >> mutations/evidence
    echo "E04 $name caught (exit=$rc): $*"
    echo "CONTROL $name"
}

# Grant while leaving the whole slot free, then falsely release a partial acquisition.
control uncharged \
    's/^[ ]*\*s = (struct cf_slot){q, e.gen, e.seq, used};$/    *s = (struct cf_slot){q == CF_RESERVED ? CF_FREE : q, e.gen, e.seq, q == CF_RESERVED ? 0u : used};/' \
    step.phase step.byte-charge
control rollback \
    's/if (k == CF_PARTIAL) return CF_DRAIN;/if (k == CF_PARTIAL) return CF_FREE;/' \
    step.phase step.byte-charge step.only-rollback-or-clear
control adjacent \
    's/^    \*s = (struct cf_slot){q, e.gen, e.seq, used};$/& ((unsigned char *)(s + 1))[0] ^= 1u;/' \
    step.neighbor-frame
# Treat older generations as current. Generation zero can also invalidate a live slot.
control stale 's/if (e\.gen != g ||/if (e.gen > g ||/' \
    step.exact-decision step.no-wrap step.phase
sha256sum --strict -c mutations/inputs
sha256sum mutations/evidence
echo "COMPLETE mutations slot"
