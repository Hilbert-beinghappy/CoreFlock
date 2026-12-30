#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/progress/bounded.sh 2>&1 | tee bounded.log
check_bounded progress
bash verification/runtime.sh progress 2>&1 | tee runtime.log
check_runtime progress progress progress
bash verification/progress/wp.sh 2>&1 | tee wp.log
check_wp progress
bash verification/progress/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C progress"
