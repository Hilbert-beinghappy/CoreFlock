#!/bin/bash
set -euo pipefail
export LC_ALL=C
tool=/work/cbmc-6.11.0-a01/cbmc
out=bytes-bounded
limit=(timeout --kill-after=3s 90s)
mkdir "$out"
printf '%s  %s\n' a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995 "$tool" |
    "${limit[@]}" sha256sum --strict -c -
"${limit[@]}" "$tool" --version | tee "$out/version" | grep -E '^6\.11\.0([[:space:]]|$)'
"${limit[@]}" sha256sum "$tool" src/cf_bytes.c include/cf_{slot,bytes}.h \
    verification/bytes/bounded.{c,sh} | tee "$out/inputs"
echo 'SC, single writer, one call. Arbitrary 32-bit fields and input/output bytes. Independent adjacent payloads and readback guards.' > "$out/scope"
args=(--c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 5
      -I include src/cf_bytes.c verification/bytes/bounded.c --function bytes_step)
run() {
    local file="$out/$1" rc=0
    shift
    local cmd=("${limit[@]}" "$tool" "${args[@]}" "$@")
    printf '%q ' "${cmd[@]}" > "$file.command"
    "${cmd[@]}" > "$file.log" 2>&1 || rc=$?
    echo "$rc" > "$file.exit"
    if ((rc)); then
        tail -100 "$file.log" >&2
        exit "$rc"
    fi
    "${limit[@]}" sha256sum "$file.log"
}

run step --all-properties --trace --unwinding-assertions --bounds-check --pointer-check \
    --pointer-primitive-check --pointer-overflow-check --signed-overflow-check \
    --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check
grep -Fx 'VERIFICATION SUCCESSFUL' "$out/step.log"
grep -E '^\*\* 0 of [1-9][0-9]* failed' "$out/step.log"
for name in bytes.decision bytes.left bytes.right bytes.readback-neighbors bytes.readback \
            frame.refusal frame.read frame.write0 frame.write1 frame.write2 frame.write3 frame.erase; do
    grep -F '[bytes_step.assertion.' "$out/step.log" | grep -F " $name: SUCCESS"
done
run witnesses -DWITNESSES --cover cover --show-test-suite
grep -E '^\*\* 30 of 30 covered ' "$out/witnesses.log"
echo 'CBMC byte checks complete'
