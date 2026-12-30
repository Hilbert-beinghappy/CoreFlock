#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/admission/bounded.sh 2>&1 | tee bounded.log
check_bounded admission
bash verification/runtime.sh admission 2>&1 | tee runtime.log
check_runtime admission admission admission
bash verification/admission/wp.sh 2>&1 | tee wp.log
check_wp admission
bash verification/admission/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 7
echo "COMPLETE C admission"
