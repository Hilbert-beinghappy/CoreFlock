#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
export LC_ALL=C
tool=/work/cbmc-6.11.0-a01/cbmc
out=use-bounded
mkdir "$out"
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
    sha256sum --strict -c -
timeout 10s "$tool" --version | tee "$out/version" | grep -E '^6\.11\.0([[:space:]]|$)'
sources=(src/cf_{use,slot}.c verification/use/bounded.c)
sha256sum "$tool" "${sources[@]}" include/cf_{use,slot}.h verification/use/bounded.sh |
    tee "$out/inputs"
cat > "$out/scope" <<'SCOPE'
SC, one exclusive window, loop-free, unwind 5. The issuer and clock are external.
Step: a valid slot with otherwise unrestricted 32-bit identity, time and evidence fields.
Pair: two full live slots with shared tags, either loses its final consumer or is mislabeled
as cache, the other has a cold-storage obligation. One ledger action per audit at most.
SCOPE
args=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 5
      -I include "${sources[@]}")
checks=(--all-properties --trace --unwinding-assertions --bounds-check --pointer-check
        --pointer-primitive-check --pointer-overflow-check --signed-overflow-check
        --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check)

run() {
    local file="$out/$1" rc=0
    shift
    local cmd=(timeout --kill-after=5s 90s "$tool" "${args[@]}" "-DCHECK_${unit^^}"
               --function "use_$unit" "$@")
    printf '%q ' "${cmd[@]}" > "$file.command"
    "${cmd[@]}" > "$file.log" 2>&1 || rc=$?
    echo "$rc" > "$file.exit"
    if ((rc)); then
        tail -100 "$file.log" >&2
        exit "$rc"
    fi
    sha256sum "$file".{command,log,exit} >> "$out/evidence"
}

for unit in step pair; do
    if [[ $unit == step ]]; then
        hits=26
        expected=(use.range use.reject use.keep use.end use.missing use.clock use.control
                  use.frame use.budget use.audit use.settled)
    else
        hits=4
        expected=(pair.stale pair.omitted-transition pair.cold pair.settled pair.no-replay)
    fi
    run "$unit" "${checks[@]}"
    log="$out/$unit.log"
    grep -Fx 'VERIFICATION SUCCESSFUL' "$log"
    grep -E '^\*\* 0 of [1-9][0-9]* failed' "$log"
    printf '%s\n' "${expected[@]}" | sort > "$out/$unit.expected"
    grep -F "[use_$unit.assertion." "$log" | tee "$out/$unit.assertions" |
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
echo 'CBMC use checks complete'
