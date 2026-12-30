#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/visit/bounded.sh 2>&1 | tee bounded.log
check_bounded visit
bash verification/runtime.sh visit 2>&1 | tee runtime.log
check_runtime visit visit visit
bash verification/visit/wp.sh 2>&1 | tee wp.log
check_wp visit
bash verification/visit/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C visit"
