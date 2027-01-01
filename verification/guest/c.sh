#!/bin/bash
set -euo pipefail
export LC_ALL=C
ulimit -c 0
out=guest
mkdir "$out"
tool=/work/cbmc-6.11.0-a01/cbmc
echo "a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995  $tool" | sha256sum --strict -c -
base=(timeout -k 3s 75s "$tool" --c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 9
      -I worker -I tests/guest worker/cf_trial.c worker/cf_progress.c tests/guest/episode.c verification/guest/bounded.c
      --function check_guest)
"${base[@]}" --all-properties --trace --unwinding-assertions --bounds-check --pointer-check \
    --pointer-primitive-check --pointer-overflow-check --signed-overflow-check \
    --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check > "$out/check" 2>&1 ||
    { tail -60 "$out/check"; exit 1; }
grep -Fx 'VERIFICATION SUCCESSFUL' "$out/check"
tail -5 "$out/check"
grep -E '^\*\* 0 of 183 failed' "$out/check"
for name in once errors first cancel unmap unlock sample order budget refuse excess small invert index fill exact extent finish sticky complement full_finish full_stop full_extent count replay clean epoch fresh route_bounds route_local route_remote route_invalid stage_guard stage_end stage_range stage_stop read_cursor read_replay read_changed release bytes elapsed drained stale live pool_cap pool_lock pool_reserve exact_mapping mapping_owner single_limit clean_reuse delivery deadline; do
    grep -F " guest.$name: SUCCESS" "$out/check"
done
"${base[@]}" -DWITNESSES --cover cover --show-test-suite > "$out/cover" 2>&1
grep -E '^\*\* 37 of 37 covered ' "$out/cover"
sha256sum "$out"/{check,cover}
bash verification/guest/build.sh
echo 'COMPLETE C guest'
