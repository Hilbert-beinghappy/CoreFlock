#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# Usage from checkout root: CC=gcc-13 bash verification/library/build.sh OUT [debug|release]
set -euo pipefail
export LC_ALL=C
source verification/library/inputs.sh
out=${1:?choose a new output directory}
mode=${2:-release}
cc=${CC:-cc}
case "$mode" in
    debug) opts=(-O0 -g3) ;;
    release) opts=(-O2 -DNDEBUG) ;;
    *) exit 64 ;;
esac
flags=(-std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow
       -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common -fPIC "${opts[@]}")
if [[ -n ${CF_SYSROOT:-} ]]; then
    flags+=("--sysroot=$CF_SYSROOT" "-B$CF_SYSROOT/usr/bin/")
    if [[ $cc == clang* ]]; then flags+=("--gcc-toolchain=$CF_SYSROOT/usr"); fi
fi
mkdir -- "$out"
mkdir -- "$out/include" "$out/obj"
cp "${headers[@]}" "$out/include/"
printf '#include "%s"\n' "${headers[@]##*/}" > "$out/include/coreflock.h"
# All public headers must coexist, including the two different action enums.
"$cc" "${flags[@]}" -I"$out/include" -x c -fsyntax-only "$out/include/coreflock.h"
objects=()
for src in "${sources[@]}"; do
    name=${src##*/}
    obj="$out/obj/${name%.c}.o"
    "$cc" "${flags[@]}" -Iinclude -Iworker -c "$src" -o "$obj"
    objects+=("$obj")
done
lib="$out/libcoreflock.a"
"${AR:-ar}" rcsD "$lib" "${objects[@]}"
"${AR:-ar}" t "$lib" | diff -u <(printf '%s\n' "${objects[@]##*/}") -
printf '%s\n' cf_access cf_add cf_admit cf_align cf_authority cf_carve cf_cell_step cf_check_mapping cf_chunk_end \
    cf_decision cf_decode32 cf_digit cf_encode32 cf_hello_ready cf_lane cf_lease_step cf_merge cf_mul cf_pair_ready cf_permit cf_progress \
    cf_receipt_result cf_service_step cf_site_distinct cf_step cf_touch cf_trial cf_use cf_visit cf_window > "$out/exports"
readelf -Ws "$lib" | awk '
  $1 ~ /^[0-9]+:$/ && $5 != "LOCAL" && $7 != "UND" {
      if ($4 != "FUNC" || $5 != "GLOBAL" || $6 != "DEFAULT") exit 1
      print $8
  }' | sort | diff -u "$out/exports" -
sha256sum "$lib"
if [[ ${CF_REPLAY:-0} == 1 ]]; then
    for suite in "${suites[@]}"; do
        trace=$suite
        if [[ $suite == cell ]]; then trace=bytes; fi
        input=tests/$trace/events.txt
        if [[ $suite == session || $suite == record ]]; then input=/dev/null; fi
        bin="$out/$suite"
        "$cc" "${flags[@]}" -I"$out/include" "tests/$suite/replay.c" "$lib" -o "$bin"
        "$bin" < "$input" > "$bin.out" 2> "$bin.err"
        test ! -s "$bin.err"
        test -s "$bin.out"
        cmp "tests/$trace/expected.txt" "$bin.out"
    done
    echo "Replayed ${#suites[@]} suites with $lib"
fi
