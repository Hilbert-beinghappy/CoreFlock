#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/hello/bounded.sh 2>&1 | tee bounded.log
check_bounded hello
bash verification/runtime.sh hello 2>&1 | tee runtime.log
check_runtime hello hello hello
bash verification/hello/wp.sh 2>&1 | tee wp.log
check_wp hello
bash verification/hello/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C hello"
