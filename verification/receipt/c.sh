#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/receipt/bounded.sh 2>&1 | tee bounded.log
check_bounded receipt
bash verification/runtime.sh receipt 2>&1 | tee runtime.log
check_runtime receipt receipt receipt
bash verification/receipt/wp.sh 2>&1 | tee wp.log
check_wp receipt
bash verification/receipt/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C receipt"
