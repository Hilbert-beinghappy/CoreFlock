#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/site/bounded.sh 2>&1 | tee bounded.log
check_bounded site
bash verification/runtime.sh site 2>&1 | tee runtime.log
check_runtime site site site
bash verification/site/wp.sh 2>&1 | tee wp.log
check_wp site
bash verification/site/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C site"
