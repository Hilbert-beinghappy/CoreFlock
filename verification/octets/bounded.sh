#!/bin/bash
set -euo pipefail
export LC_ALL=C
tool=/work/cbmc-6.11.0-a01/cbmc
out=octets-bounded
limit=(timeout --kill-after=3s 90s)
mkdir "$out"
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
    "${limit[@]}" sha256sum --strict -c -
"${limit[@]}" "$tool" --version | tee "$out/version" | grep -E '^6\.11\.0([[:space:]]|$)'
"${limit[@]}" sha256sum "$tool" worker/cf_octets.{c,h} \
    verification/octets/bounded.{c,sh} | tee "$out/inputs"
echo 'SC, one harness invocation, two encode and two decode calls. Arbitrary 32-bit word and independent four octets. No environment reads.' > "$out/scope"
args=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 5
      -I worker worker/cf_octets.c verification/octets/bounded.c --function check_octets)
run() {
    local file="$out/$1" rc=0
    shift
    local cmd=("${limit[@]}" "$tool" "${args[@]}" "$@")
    printf '%q ' "${cmd[@]}" > "$file.command"
    "${cmd[@]}" > "$file.log" 2>&1 || rc=$?
    echo "$rc" > "$file.exit"
    if ((rc)); then
        tail -100 "$file.log" >&2
        exit "$rc"
    fi
    "${limit[@]}" sha256sum "$file.log"
}

run step --all-properties --trace --unwinding-assertions --bounds-check --pointer-check \
    --pointer-primitive-check --pointer-overflow-check --signed-overflow-check \
    --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check
grep -Fx 'VERIFICATION SUCCESSFUL' "$out/step.log"
grep -E '^\*\* 0 of 14 failed' "$out/step.log"
for name in word bytes order; do
    grep -F '[check_octets.assertion.' "$out/step.log" | grep -F " octets.$name: SUCCESS"
done
run witnesses -DWITNESSES --cover cover --show-test-suite
grep -E '^\*\* 6 of 6 covered ' "$out/witnesses.log"
echo "CBMC octets checks complete"
