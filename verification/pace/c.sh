#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/pace/bounded.sh 2>&1 | tee bounded.log
check_bounded pace
bash verification/runtime.sh pace 2>&1 | tee runtime.log
check_runtime pace pace pace
bash verification/pace/wp.sh 2>&1 | tee wp.log
check_wp pace
bash verification/pace/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C pace"
