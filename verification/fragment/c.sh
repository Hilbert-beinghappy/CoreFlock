#!/bin/bash
set -euo pipefail
export LC_ALL=C
sha256sum --strict -c verification/fragment/reference.txt
source verification/gates.sh
run_gates fragment
