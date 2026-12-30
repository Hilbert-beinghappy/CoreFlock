#!/bin/bash
# Each child owns a separate output directory. All exit statuses are mandatory.
set -euo pipefail
export LC_ALL=C
sha256sum -c verification/reference.txt
sed -n '/^\/\*@/,/^\*\//p' src/cf_slot.c | diff -u verification/slot.acsl -
status=0
for gate in runtime bounded wp mutations; do
  bash "verification/$gate.sh" > "$gate.log" 2>&1 &
  jobshell[$status]=$!
  status=$((status + 1))
done
result=0
i=0
for gate in runtime bounded wp mutations; do
  rc=0
  wait "${jobshell[$i]}" || rc=$?
  cat "$gate.log"
  printf 'GATE %s exit=%d\n' "$gate" "$rc"
  if ((rc)); then result=1; fi
  i=$((i+1))
done
exit "$result"
