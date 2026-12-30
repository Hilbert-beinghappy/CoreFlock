#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/lane/bounded.sh 2>&1 | tee bounded.log
check_bounded lane
bash verification/runtime.sh lane 2>&1 | tee runtime.log
check_runtime lane lane lane
bash verification/lane/wp.sh 2>&1 | tee wp.log
check_wp lane
bash verification/lane/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C lane"
