#!/bin/bash
# Run from the batch root on A. Store raw results even on failure.
set -euo pipefail
export LC_ALL=C
suffix=${COREFLOCK_CBMC_BATCH-01}
[[ $suffix =~ ^[0-9]{2}$ ]] || exit 64
tool=/work/cbmc-6.11.0-a$suffix/cbmc
mkdir -p bounded-results
out=$(mktemp -d bounded-results/run.XXXXXXXX)
echo "CBMC evidence: $out"
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
  sha256sum --strict -c -
"$tool" --version | tee "$out/version" | grep -E '^6\.11\.0([[:space:]]|$)'
sha256sum "$tool" verification/bounded.{c,sh} include/cf_slot.h src/cf_slot.c > "$out/inputs"
args=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 5
      -I include src/cf_slot.c verification/bounded.c)
checks=(--all-properties --trace --unwinding-assertions --bounds-check --pointer-check
        --pointer-primitive-check --pointer-overflow-check --signed-overflow-check
        --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check)
echo 'Single writer, one thread, SC. Step: either of two slots, one event. Recovery: one slot, four evidence events, up to four reuse events.' > "$out/scope"
run() {
  local name=$1 rc=0
  shift
  printf '%q ' "$tool" "${args[@]}" "$@" > "$out/$name.command"
  printf '\n' >> "$out/$name.command"
  "$tool" "${args[@]}" "$@" > "$out/$name.log" 2>&1 || rc=$?
  echo "$rc" > "$out/$name.exit"
  if (( rc )); then
    tail -100 "$out/$name.log" >&2
    return "$rc"
  fi
  sha256sum "$out/$name.log"
}

# Build one harness at a time. CBMC can list properties outside the selected
# entry point as successful even if symbolic execution never visited them.
for unit in step recovery; do
  if [[ $unit == step ]]; then
    mode=-DCHECK_STEP
    other=slot_recovery
    expected=(step.exact-decision step.neighbor-frame step.rejection-frame step.phase
              step.identity step.byte-charge step.only-rollback-or-clear step.no-wrap)
  else
    mode=-DCHECK_RECOVERY
    other=slot_step
    expected=(trace.evidence-path trace.stable-tag trace.no-early-reuse trace.cleaned
              trace.reborrow trace.late-completion)
  fi
  run "$unit" "$mode" --function "slot_$unit" "${checks[@]}"
  log="$out/$unit.log"
  grep -Fx 'VERIFICATION SUCCESSFUL' "$log"
  grep -E '^\*\* 0 of [1-9][0-9]* failed' "$log"
  if grep -F "[$other." "$log"; then
    echo "Unexpected property from $other" >&2
    exit 1
  fi
  for name in "${expected[@]}"; do
    grep -F "[slot_$unit.assertion." "$log" | grep -F "$name: SUCCESS"
  done
done

# Coverage cannot be combined with unwinding assertions. Keep the same
# unwind limit and demand concrete witnesses after both proof runs succeed.
run step-witnesses -DCHECK_STEP --function slot_step -DWITNESSES --cover cover --show-test-suite
grep -E '^\*\* 14 of 14 covered ' "$out/step-witnesses.log"
run recovery-witnesses -DCHECK_RECOVERY --function slot_recovery -DWITNESSES --cover cover --show-test-suite
grep -E '^\*\* 9 of 9 covered ' "$out/recovery-witnesses.log"
echo 'CBMC slot checks complete'
