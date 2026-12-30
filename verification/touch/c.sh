#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/touch/bounded.sh 2>&1 | tee bounded.log
check_bounded touch
bash verification/runtime.sh touch 2>&1 | tee runtime.log
check_runtime touch touch touch
bash verification/touch/wp.sh 2>&1 | tee wp.log
check_wp touch
bash verification/touch/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C touch"
