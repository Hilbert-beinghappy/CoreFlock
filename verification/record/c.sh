#!/bin/bash
set -euo pipefail
export LC_ALL=C
ulimit -c 0
out=record
mkdir "$out"
tool=/work/cbmc-6.11.0-a01/cbmc
echo "a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995  $tool" | sha256sum --strict -c -
base=(timeout -k 3s 75s "$tool" --c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 14
      -I worker -I tests/record worker/cf_{pair,hello,octets}.c verification/record/bounded.c
      --function check_record)
"${base[@]}" --all-properties --trace --unwinding-assertions --bounds-check --pointer-check \
    --pointer-primitive-check --pointer-overflow-check --signed-overflow-check \
    --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check > "$out/check" 2>&1 ||
    { tail -60 "$out/check"; exit 1; }
grep -Fx 'VERIFICATION SUCCESSFUL' "$out/check"
grep -E '^\*\* 0 of 21 failed' "$out/check"
for name in exact complete current; do
    grep -F " record.$name: SUCCESS" "$out/check"
done
"${base[@]}" -DWITNESSES --cover cover --show-test-suite > "$out/cover" 2>&1
grep -E '^\*\* 6 of 6 covered ' "$out/cover"
sha256sum "$out"/{check,cover}
bash verification/record/build.sh
bash verification/runtime.sh record 2>&1 | tee record/runtime.log
test "$(grep -c '^E05 .* PASS ' record/runtime.log)" = 4
grep -Fxq 'COMPLETE runtime record' record/runtime.log
echo 'COMPLETE C record'
