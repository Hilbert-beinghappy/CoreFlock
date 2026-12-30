#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/mapping/bounded.sh 2>&1 | tee bounded.log
check_bounded mapping
bash verification/runtime.sh mapping 2>&1 | tee runtime.log
check_runtime mapping mapping mapping
bash verification/mapping/wp.sh 2>&1 | tee wp.log
check_wp mapping
bash verification/mapping/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C mapping"
