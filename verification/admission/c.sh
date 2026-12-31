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
for cc in gcc-13 clang-18; do
    for opt in 0 2; do
        dest="page-$cc-$opt"
        "$cc" -std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow -O"$opt" \
            -Iworker worker/cf_admission.c tests/admission/page.c -o "$dest"
        "./$dest" | grep -Fx "denied 2 reads 1 public 4096"
        sha256sum "$dest"
        loss="loss-$cc-$opt"
        "$cc" -std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow -O"$opt" \
            -Iworker tests/admission/loss.c -o "$loss"
        "./$loss" | grep -Fx "lost 1608515584 2097152 1"
        sha256sum "$loss"
        replica="replica-$cc-$opt"
        "$cc" -std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow -O"$opt" \
            -Iworker tests/admission/replica.c -o "$replica"
        "./$replica" | grep -Fx "isolated 20 rechecked 20"
        sha256sum "$replica"
        span="span-$cc-$opt"
        "$cc" -std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow -O"$opt" \
            -Iworker tests/admission/span.c -o "$span"
        "./$span" | grep -Fx "views 128 scratch 2097152"
        sha256sum "$span"
    done
done
echo "COMPLETE C admission"
