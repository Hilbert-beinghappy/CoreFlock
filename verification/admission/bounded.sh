#!/bin/bash
set -euo pipefail
export LC_ALL=C
tool=/work/cbmc-6.11.0-a01/cbmc
out=admission-bounded
limit=(timeout --kill-after=3s 90s)
mkdir "$out"
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
    "${limit[@]}" sha256sum --strict -c -
"${limit[@]}" "$tool" --version | tee "$out/version" | grep -E '^6\.11\.0([[:space:]]|$)'
"${limit[@]}" sha256sum "$tool" worker/cf_admission.{c,h} worker/cf_page_guard.h worker/cf_provider_loss.h worker/cf_replica.h worker/cf_view_span.h \
    verification/admission/bounded.{c,sh} | tee "$out/inputs"
echo 'SC, single writer, admission, page guard loss, replica and view policies. Arbitrary 20-word input, 64 bits per word. No environment reads.' > "$out/scope"
args=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 5
      -I worker worker/cf_admission.c verification/admission/bounded.c --function check_admission)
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
grep -E '^\*\* 0 of 46 failed' "$out/step.log"
for name in range session slot route derived bytes page silent protection restart loss span empty identity deliver repair isolate stage quarantine invalid done busy code boundary prefix; do
    grep -F '[check_admission.assertion.' "$out/step.log" | grep -F " admission.$name: SUCCESS"
done
run witnesses -DWITNESSES --cover cover --show-test-suite
grep -E '^\*\* 22 of 22 covered ' "$out/witnesses.log"
echo "CBMC admission checks complete"
