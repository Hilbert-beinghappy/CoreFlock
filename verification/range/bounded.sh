#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# Run from a clean batch on A, with a dedicated log for each CBMC command.
set -euo pipefail
export LC_ALL=C
suffix=${COREFLOCK_CBMC_BATCH-01}
[[ $suffix =~ ^[0-9]{2}$ ]] || exit 64
tool=/work/cbmc-6.11.0-a$suffix/cbmc
mkdir -p bounded-results
out=$(mktemp -d bounded-results/range.XXXXXXXX)
echo "CBMC range evidence: $out"
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
  sha256sum --strict -c -
timeout 10s "$tool" --version | tee "$out/version" | grep -E '^6\.11\.0([[:space:]]|$)'
sha256sum "$tool" verification/range/bounded.{c,sh} include/cf_range.h src/cf_range.c > "$out/inputs"
cat > "$out/scope" <<'SCOPE'
Linux x86_64 LP64. One writer, one thread, SC, one call with two symbolic neighbors.
Carve success also checks two merges. No loops expected. Unwind 2 with assertions.
Add and merge: all uint64_t operands. U = UINT64_MAX.
Multiply: [0,7]^2 or (U-d,0), (U-d,1), (2^32-2+d,2^32),
(floor(U/3)-1+d,3), (d,U), d in 0..3.
Align and carve: x in 0..31 or U-31..U with a in {0,1,8,U}, or x in 12..19 with a=6.
Carve hi and n unrestricted. Coverage runs are separate from safety checks.
SCOPE
cat "$out/scope"
args=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 2 --drop-unused-functions
      -I include src/cf_range.c verification/range/bounded.c)
checks=(--all-properties --trace --unwinding-assertions --bounds-check --pointer-check
        --pointer-primitive-check --pointer-overflow-check --signed-overflow-check
        --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check)
run() {
  local name=$1 rc=0
  shift
  local cmd=(timeout --kill-after=5s 90s "$tool" "${args[@]}" "$@")
  printf '%q ' "${cmd[@]}" > "$out/$name.command"
  printf '\n' >> "$out/$name.command"
  "${cmd[@]}" > "$out/$name.log" 2>&1 || rc=$?
  echo "$rc" > "$out/$name.exit"
  if ((rc)); then
    echo "CBMC $name exit=$rc" >&2
    tail -80 "$out/$name.log" >&2
    return "$rc"
  fi
  sha256sum "$out/$name.log"
}

for unit in add mul align carve merge; do
  case "$unit" in
    add) count=2 ;;
    mul) count=7 ;;
    align) count=6 ;;
    carve) count=8 ;;
    merge) count=4 ;;
  esac
  entry=("-DCHECK_${unit^^}" --function "range_$unit")
  run "$unit" "${entry[@]}" "${checks[@]}"
  log="$out/$unit.log"
  grep -Fx 'VERIFICATION SUCCESSFUL' "$log"
  grep -E '^\*\* 0 of [1-9][0-9]* failed' "$log"
  expected=(exact-decision result refusal neighbors)
  if [[ $unit == carve ]]; then expected+=(round-trip); fi
  for name in "${expected[@]}"; do
    grep -F "[range_$unit.assertion." "$log" | grep -F "range.$name: SUCCESS"
  done
  run "$unit-witnesses" "${entry[@]}" -DWITNESSES --cover cover --show-test-suite
  grep -E "^\*\* $count of $count covered " "$out/$unit-witnesses.log"
done
echo 'CBMC range checks complete'
