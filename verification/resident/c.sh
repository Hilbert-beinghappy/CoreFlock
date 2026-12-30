#!/bin/bash
set -euo pipefail
export LC_ALL=C
ulimit -c 0
out=resident
mkdir "$out"
tool=/work/cbmc-6.11.0-a01/cbmc
echo "a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995  $tool" | sha256sum --strict -c -
base=(timeout -k 3s 75s "$tool" --c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 14
      -I worker -I tests/resident worker/cf_{service,octets}.c verification/resident/bounded.c
      --function check_resident)
"${base[@]}" --all-properties --trace --unwinding-assertions --bounds-check --pointer-check \
    --pointer-primitive-check --pointer-overflow-check --signed-overflow-check \
    --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check > "$out/check" 2>&1 ||
    { tail -60 "$out/check"; exit 1; }
grep -Fx 'VERIFICATION SUCCESSFUL' "$out/check"
grep -E '^\*\* 0 of 17 failed' "$out/check"
for name in exact phase replay; do
    grep -F " resident.$name: SUCCESS" "$out/check"
done
"${base[@]}" -DWITNESSES --cover cover --show-test-suite > "$out/cover" 2>&1
grep -E '^\*\* 6 of 6 covered ' "$out/cover"
sha256sum "$out"/{check,cover}
bash verification/resident/build.sh
bash verification/resident/mutations.sh 2>&1 | tee resident/mutations.log
test "$(grep -c '^REJECTED resident ' resident/mutations.log)" = 4
bash verification/runtime.sh resident 2>&1 | tee resident/runtime.log
test "$(grep -c '^E05 .* PASS ' resident/runtime.log)" = 4
grep -Fxq 'COMPLETE runtime resident' resident/runtime.log
echo 'COMPLETE C resident'
