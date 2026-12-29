#!/bin/bash
# Each child owns a separate output directory. All exit statuses are mandatory.
set -euo pipefail
export LC_ALL=C
sha256sum --strict -c verification/reference.txt
sed -n '/^\/\*@/,/^\*\//p' src/cf_slot.c | diff -u verification/slot.acsl -
source verification/gates.sh
run_gates slot
