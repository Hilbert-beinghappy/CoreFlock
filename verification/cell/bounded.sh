#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
export LC_ALL=C
tool=/work/cbmc-6.11.0-a01/cbmc
out=cell-bounded
mkdir "$out"
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
    sha256sum --strict -c -
timeout 10s "$tool" --version | tee "$out/version" | grep -E '^6\.11\.0([[:space:]]|$)'
sources=(src/cf_{cell,slot,bytes}.c verification/cell/bounded.c)
sha256sum "$tool" "${sources[@]}" include/cf_{cell,slot,bytes}.h verification/cell/bounded.sh |
    tee "$out/inputs"
cat > "$out/scope" <<'SCOPE'
SC, one thread, exclusive ownership. Unwind 6 covers five accounting buckets plus exit.
Step: either of two cells, selected cell safe, neighbor phase 0-6, other neighbor words
arbitrary, arbitrary request and operation, initialized readback with adjacent guards.
Recovery: one empty cell, 22 calls, lengths 1-4, nonzero byte 1-255, final byte index.
The supervisor supplies genuine local completion and reconciliation events.
SCOPE
args=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 6
      -I include "${sources[@]}")
checks=(--all-properties --trace --unwinding-assertions --bounds-check --pointer-check
        --pointer-primitive-check --pointer-overflow-check --signed-overflow-check
        --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check)

run() {
    local file="$out/$1" rc=0
    shift
    local cmd=(timeout --kill-after=5s 90s "$tool" "${args[@]}" "-DCHECK_${unit^^}"
               --function "cell_$unit" "$@")
    printf '%q ' "${cmd[@]}" > "$file.command"
    "${cmd[@]}" > "$file.log" 2>&1 || rc=$?
    echo "$rc" > "$file.exit"
    if ((rc)); then
        tail -100 "$file.log" >&2
        exit "$rc"
    fi
    sha256sum "$file".{command,log,exit} >> "$out/evidence"
}

for unit in step recovery; do
    if [[ $unit == step ]]; then
        hits=28
        expected=(cell.decision cell.neighbor cell.refusal cell.slot cell.charge cell.no-reuse
                  cell.no-clear cell.receipt cell.reisolate cell.safe cell.payload cell.readback)
    else
        hits=4
        expected=(path.dirty path.wait-drain path.first-wipe path.receipt-expired path.clean
                  path.reborrow path.old-generation path.zero-read)
    fi
    run "$unit" "${checks[@]}"
    log="$out/$unit.log"
    grep -Fx 'VERIFICATION SUCCESSFUL' "$log"
    grep -E '^\*\* 0 of [1-9][0-9]* failed' "$log"
    printf '%s\n' "${expected[@]}" | sort > "$out/$unit.expected"
    grep -F "[cell_$unit.assertion." "$log" | tee "$out/$unit.assertions" |
        awk '$NF=="SUCCESS" {key=$(NF-1); sub(/:$/, "", key); print key}' |
        sort > "$out/$unit.actual"
    diff -u "$out/$unit.expected" "$out/$unit.actual"
    cat "$out/$unit.assertions"
    # Coverage and unwinding assertions need separate runs with identical bounds.
    run "$unit-witnesses" -DWITNESSES --cover cover --show-test-suite
    grep -E "^\\*\\* $hits of $hits covered " "$out/$unit-witnesses.log"
done
sha256sum --strict -c "$out/inputs"
sha256sum "$out/scope" "$out/evidence"
echo 'CBMC cell checks complete'
