#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/decimal/bounded.sh 2>&1 | tee bounded.log
check_bounded decimal
bash verification/runtime.sh decimal 2>&1 | tee runtime.log
check_runtime decimal decimal decimal
bash verification/decimal/wp.sh 2>&1 | tee wp.log
check_wp decimal
bash verification/decimal/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C decimal"
