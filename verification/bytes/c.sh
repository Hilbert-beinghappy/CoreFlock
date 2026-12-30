#!/bin/bash
set -euo pipefail
export LC_ALL=C
sha256sum --strict -c verification/bytes/reference.txt
source verification/gates.sh
run_gates bytes
