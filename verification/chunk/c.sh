#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/chunk/bounded.sh 2>&1 | tee bounded.log
check_bounded chunk
bash verification/runtime.sh chunk 2>&1 | tee runtime.log
check_runtime chunk chunk chunk
bash verification/chunk/wp.sh 2>&1 | tee wp.log
check_wp chunk
bash verification/chunk/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C chunk"
