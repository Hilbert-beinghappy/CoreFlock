#!/bin/bash
set -euo pipefail
export LC_ALL=C
sha256sum --strict -c verification/use/reference.txt
source verification/gates.sh
run_gates use
