#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/window/bounded.sh 2>&1 | tee bounded.log
check_bounded window
bash verification/runtime.sh window 2>&1 | tee runtime.log
check_runtime window window window
bash verification/window/wp.sh 2>&1 | tee wp.log
check_wp window
bash verification/window/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C window"
