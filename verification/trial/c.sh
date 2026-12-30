#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/trial/bounded.sh 2>&1 | tee bounded.log
check_bounded trial
bash verification/runtime.sh trial 2>&1 | tee runtime.log
check_runtime trial trial trial
bash verification/trial/wp.sh 2>&1 | tee wp.log
check_wp trial
bash verification/trial/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C trial"
