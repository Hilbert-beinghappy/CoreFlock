#!/bin/bash
set -euo pipefail
export LC_ALL=C
sha256sum --strict -c verification/lifetime/reference.txt
source verification/gates.sh
# A zero exit alone, even with a copied completion line, must never admit a
# missing replay. Use fresh disposable children without touching the real run.
for control in truncated marker-only; do
    mkdir -p "$control/verification" "$control/tests/lifetime"
    cp tests/lifetime/expected.txt "$control/tests/lifetime/"
    if [[ $control == truncated ]]; then
        echo ':' > "$control/verification/runtime.sh"
    else
        echo 'echo "COMPLETE runtime lifetime"' > "$control/verification/runtime.sh"
    fi
    rc=0
    (cd "$control" && bash -euo pipefail -c 'source ../verification/gates.sh; run_gates lifetime') \
        > "$control/log" 2>&1 || rc=$?
    test "$rc" = 1
    require_line "$control/log" 'GATE runtime exit=1'
    if grep -q '^COMPLETE C ' "$control/log"; then exit 1; fi
    echo "REJECTED $control"
done
bash verification/lifetime/mutations.sh 2>&1 | tee mutations.log
for name in missed-revoke wrong-owner early-return; do
    require_line mutations.log "CONTROL $name"
    base="lifetime-controls/$name"
    test -f "$base" && test -x "$base" && test -s "$base" || exit 1
    test -s "$base.command"
    test -s "$base.patch"
    printf "1\n" | cmp - "$base.exit"
    test -s "$base.err" && test -s "$base.out" || exit 1
done
require_line mutations.log 'COMPLETE mutations lifetime'
run_gates lifetime
