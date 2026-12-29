#!/bin/bash
set -euo pipefail
export LC_ALL=C
sha256sum --strict -c verification/fragment/reference.txt
gates=(runtime bounded wp)
for gate in "${gates[@]}"; do
    if [[ $gate == runtime ]]; then
        bash verification/runtime.sh fragment > "$gate.log" 2>&1 &
    else
        bash "verification/range/$gate.sh" > "$gate.log" 2>&1 &
    fi
    pids+=("$!")
done
result=0
for i in "${!gates[@]}"; do
    rc=0
    wait "${pids[$i]}" || rc=$?
    cat "${gates[$i]}.log"
    printf 'GATE %s exit=%d\n' "${gates[$i]}" "$rc"
    if ((rc)); then result=1; fi
done
exit "$result"
