#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/pair/bounded.sh 2>&1 | tee bounded.log
check_bounded pair
bash verification/runtime.sh pair 2>&1 | tee runtime.log
check_runtime pair pair pair
bash verification/pair/wp.sh 2>&1 | tee wp.log
check_wp pair
bash verification/pair/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C pair"
