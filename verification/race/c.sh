#!/bin/bash
# Check the negative detector independently of any worker unit.
set -euo pipefail
export LC_ALL=C TSAN_OPTIONS=halt_on_error=1:exitcode=84
ulimit -c 0
mkdir race
clang-18 -std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow \
    -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common \
    -g -O0 -fno-omit-frame-pointer -fsanitize=thread -fno-sanitize-recover=all \
    -pthread -DBAD_THREAD verification/race/control.c -o race/control
sha256sum race/control
for fn in main write_shared; do
    objdump -d --disassemble="$fn" race/control > "race/$fn.asm"
    grep -E 'call.*<__tsan_write4>' "race/$fn.asm"
done
for ((i=1;i<=12;i++)); do
    for ((j=1;j<=48;j++)); do
        log=race/$i-$j
        rc=0
        timeout -k 1s 5s race/control >"$log.out" 2>"$log.err" || rc=$?
        echo "$rc" >"$log.status"
        test ! -s "$log.out"
        if grep -Eq '^ThreadSanitizer: CHECK failed: tsan_platform_linux.cpp:[0-9]+ .*personality.*ADDR_NO_RANDOMIZE' "$log.err" &&
           ! grep -Eq 'WARNING: ThreadSanitizer|SUMMARY: ThreadSanitizer' "$log.err" &&
           ((rc == 139)); then
            continue
        fi
        if ((rc != 84)) || ! grep -Fq 'ThreadSanitizer: data race' "$log.err"; then
            cat "$log.err" >&2
            echo "FAIL sample=$i exit=$rc" >&2
            exit 1
        fi
        echo "DETECTED sample=$i starts=$j exit=$rc"
        break
    done
    ((j <= 48)) || exit 77
done
echo 'COMPLETE C race'
