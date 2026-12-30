#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/service/bounded.sh 2>&1 | tee bounded.log
check_bounded service
bash verification/runtime.sh service 2>&1 | tee runtime.log
check_runtime service service service
bash verification/service/wp.sh 2>&1 | tee wp.log
check_wp service
bash verification/service/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C service"
