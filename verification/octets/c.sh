#!/bin/bash
set -euo pipefail
export LC_ALL=C
source verification/gates.sh
bash verification/octets/bounded.sh 2>&1 | tee bounded.log
check_bounded octets
bash verification/runtime.sh octets 2>&1 | tee runtime.log
check_runtime octets octets octets
bash verification/octets/wp.sh 2>&1 | tee wp.log
check_wp octets
bash verification/octets/mutations.sh 2>&1 | tee mutations.log
test "$(grep -c '^REJECTED ' mutations.log)" = 5
echo "COMPLETE C octets"
