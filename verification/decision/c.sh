#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/decision/bounded.sh 2>&1 | tee bounded.log
check_bounded decision
bash verification/runtime.sh decision 2>&1 | tee runtime.log
check_runtime decision decision decision
bash verification/decision/wp.sh 2>&1 | tee wp.log
check_wp decision
bash verification/decision/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C decision"
