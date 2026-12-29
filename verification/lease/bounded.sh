#!/bin/bash
# E04 on A. No product code or test paths outside this lease unit.
set -euo pipefail
export LC_ALL=C
tool=/work/cbmc-6.11.0-a01/cbmc
out=lease-bounded
mkdir "$out"
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
    sha256sum --strict -c -
"$tool" --version | tee "$out/version" | grep -E '^6\.11\.0([[:space:]]|$)'
sha256sum "$tool" src/cf_lease.c include/cf_{slot,lease}.h verification/lease/bounded.{c,sh} |
    tee "$out/inputs"
echo 'SC, one local writer. Step: two adjacent records, one action. Recovery: one record, up to 14 notices, including retirement at the last boot.' > "$out/scope"
args=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 5
      -I include src/cf_lease.c verification/lease/bounded.c)
checks=(--all-properties --trace --unwinding-assertions --bounds-check --pointer-check
        --pointer-primitive-check --pointer-overflow-check --signed-overflow-check
        --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check)
run() {
    local file="$out/$1" rc=0
    shift
    local cmd=(timeout --kill-after=5s 90s "$tool" "${args[@]}" "-DCHECK_${unit^^}" --function "lease_$unit" "$@")
    printf '%q ' "${cmd[@]}" > "$file.command"
    "${cmd[@]}" > "$file.log" 2>&1 || rc=$?
    printf '%s\n' "$rc" > "$file.exit"
    if ((rc)); then
        tail -100 "$file.log" >&2
        exit "$rc"
    fi
    sha256sum "$file.log"
}

for unit in step recovery; do
    if [[ $unit == step ]]; then
        hits=22
        expected=(lease.decision lease.neighbor lease.frame lease.mode-phase lease.finite-words
                  lease.replay-shape lease.original lease.hazard lease.isolation lease.revoke)
    else
        hits=4
        expected=(path.unverified path.publish-once path.wait-drain path.restart
                  path.old-boot path.repeated-loss path.clear path.exhausted)
    fi
    run "$unit" "${checks[@]}"
    log="$out/$unit.log"
    grep -Fx 'VERIFICATION SUCCESSFUL' "$log"
    grep -E '^\*\* 0 of [1-9][0-9]* failed' "$log"
    for name in "${expected[@]}"; do
        grep -F "[lease_$unit.assertion." "$log" | grep -F " $name: SUCCESS"
    done
    # Cover separately, with the same bounds, only after all assertions pass.
    run "$unit-witnesses" -DWITNESSES --cover cover --show-test-suite
    grep -E "^\\*\\* $hits of $hits covered " "$out/$unit-witnesses.log"
done
echo 'CBMC lease checks complete'
