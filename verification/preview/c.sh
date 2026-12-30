#!/bin/bash
set -euo pipefail
export LC_ALL=C
ulimit -c 0
out=preview
mkdir "$out"
tool=/work/cbmc-6.11.0-a01/cbmc
echo "a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995  $tool" | sha256sum --strict -c -
base=(timeout -k 3s 75s "$tool" --c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 17
      -I worker -I cli worker/cf_admission.c verification/preview/bounded.c
      --function check_preview)
"${base[@]}" --all-properties --trace --unwinding-assertions --bounds-check --pointer-check \
    --pointer-primitive-check --pointer-overflow-check --signed-overflow-check \
    --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check > "$out/check" 2>&1 ||
    { tail -60 "$out/check"; exit 1; }
grep -Fx 'VERIFICATION SUCCESSFUL' "$out/check"
grep -E '^\*\* 0 of 12 failed' "$out/check"
for name in span format hidden bound retry exact; do
    grep -F " preview.$name: SUCCESS" "$out/check"
done
"${base[@]}" -DWITNESSES --cover cover --show-test-suite > "$out/cover" 2>&1
grep -E '^\*\* 4 of 4 covered ' "$out/cover"
sha256sum "$out"/{check,cover}
bash verification/preview/build.sh
bash verification/runtime.sh preview 2>&1 | tee preview/runtime.log
test "$(grep -c '^E05 .* PASS ' preview/runtime.log)" = 4
grep -Fxq 'COMPLETE runtime preview' preview/runtime.log
echo 'COMPLETE C preview'
