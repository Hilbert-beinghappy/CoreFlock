#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/authority/bounded.sh 2>&1 | tee bounded.log
check_bounded authority
bash verification/runtime.sh authority 2>&1 | tee runtime.log
check_runtime authority authority authority
bash verification/authority/wp.sh 2>&1 | tee wp.log
check_wp authority
bash verification/authority/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C authority"
