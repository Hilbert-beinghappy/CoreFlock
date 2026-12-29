#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# E02 on A. No target executable is started here.
set -euo pipefail
export LC_ALL=C
umask 077
out=link-results
mkdir "$out"
units=(slot range lease bytes cell use)
for u in "${units[@]}"; do
    test -s "src/cf_$u.c" && test -s "include/cf_$u.h" || exit 1
    inputs+=("src/cf_$u.c" "include/cf_$u.h")
done
printf '%s\n' "${inputs[@]}" | sort > "$out/expected-inputs"
printf '%s\n' src/*.c include/*.h | sort | diff -u "$out/expected-inputs" -
sha256sum "${inputs[@]}" verification/link/c.sh > "$out/inputs"
packages=/usr/local/share/coreflock-build-packages.tsv
test -s "$packages"
sha256sum "$packages" "$(command -v gcc-13)" "$(command -v clang-18)" \
    "$(command -v ld)" "$(command -v readelf)" | tee "$out/toolchain"
test "$(gcc-13 -dumpfullversion)" = 13.3.0
test "$(clang-18 -dumpversion)" = 18.1.3
printf '%s\n' cf_access cf_add cf_align cf_carve cf_cell_step cf_lease_step cf_merge \
    cf_mul cf_step cf_use > "$out/exports"

# Compile-time ABI probe only. No definitions or runtime dependencies.
cat > "$out/abi.c" <<'ABI'
#include <limits.h>
#include <stddef.h>
#include "cf_slot.h"
#include "cf_range.h"
#include "cf_lease.h"
#include "cf_bytes.h"
#include "cf_cell.h"
#include "cf_use.h"
_Static_assert(__STDC_VERSION__ == 201710L && CHAR_BIT == 8 && sizeof(void *) == 8, "C17 ABI");
#define L(t, s, a) _Static_assert(sizeof(struct t) == (s) && _Alignof(struct t) == (a), #t)
#define M(t, f, o, k) _Static_assert(offsetof(struct t, f) == (o) && \
    _Generic(((struct t *)0)->f, k: 1, default: 0), #t "." #f)
#define W(t, f, o) M(t, f, o, uint32_t)
#define F(fn, ...) _Static_assert(_Generic(&fn, uint32_t (*)(__VA_ARGS__): 1, default: 0), #fn)
L(cf_slot, 16, 4);
W(cf_slot, phase, 0); W(cf_slot, gen, 4); W(cf_slot, seq, 8); W(cf_slot, used, 12);
L(cf_event, 16, 4);
W(cf_event, kind, 0); W(cf_event, gen, 4); W(cf_event, seq, 8); W(cf_event, size, 12);
L(cf_span, 16, 8);
M(cf_span, lo, 0, uint64_t); M(cf_span, hi, 8, uint64_t);
L(cf_plan, 48, 8);
M(cf_plan, left, 0, struct cf_span); M(cf_plan, body, 16, struct cf_span);
M(cf_plan, right, 32, struct cf_span);
L(cf_lease, 24, 4);
W(cf_lease, mode, 0); W(cf_lease, boot, 4); M(cf_lease, slot, 8, struct cf_slot);
L(cf_notice, 16, 4);
W(cf_notice, kind, 0); W(cf_notice, boot, 4); W(cf_notice, gen, 8); W(cf_notice, evidence, 12);
L(cf_payload, 4, 1);
M(cf_payload, b0, 0, uint8_t); M(cf_payload, b1, 1, uint8_t);
M(cf_payload, b2, 2, uint8_t); M(cf_payload, b3, 3, uint8_t);
L(cf_cell, 24, 4);
M(cf_cell, slot, 0, struct cf_slot); M(cf_cell, payload, 16, struct cf_payload);
W(cf_cell, wiped, 20);
L(cf_request, 20, 4);
W(cf_request, kind, 0); W(cf_request, gen, 4); W(cf_request, seq, 8);
W(cf_request, index, 12); W(cf_request, value, 16);
L(cf_evidence, 32, 4);
W(cf_evidence, slot, 0); W(cf_evidence, owner, 4); W(cf_evidence, gen, 8);
W(cf_evidence, revision, 12); W(cf_evidence, used, 16); W(cf_evidence, until, 20);
W(cf_evidence, grant, 24); W(cf_evidence, holder, 28);
F(cf_step, struct cf_slot *, struct cf_event);
F(cf_add, uint64_t, uint64_t, uint64_t *);
F(cf_mul, uint64_t, uint64_t, uint64_t *);
F(cf_align, uint64_t, uint64_t, uint64_t *);
F(cf_carve, struct cf_span, uint64_t, uint64_t, struct cf_plan *);
F(cf_merge, struct cf_span, struct cf_span, struct cf_span *);
F(cf_lease_step, struct cf_lease *, struct cf_notice);
F(cf_access, struct cf_slot, struct cf_payload *, uint32_t, uint32_t, uint32_t, uint32_t,
  uint32_t, uint32_t *);
F(cf_cell_step, struct cf_cell *, uint32_t, struct cf_request, uint32_t *);
F(cf_use, struct cf_slot, uint32_t, uint32_t, uint32_t, uint32_t, struct cf_evidence);
ABI

strict=(-std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow
        -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common -fPIC -Iinclude)
run() {
    printf '%q ' "$@" >> "$out/commands"
    printf '\n' >> "$out/commands"
    "$@"
}
check_elf() {
    local machine=$1 type=$2 file=$3
    readelf -hW "$file" > "$file.elf" || return 1
    grep -Eq 'Class: +ELF64$' "$file.elf" || return 1
    grep -Eq 'Data: +.*little endian$' "$file.elf" || return 1
    grep -Eq "Type: +$type " "$file.elf" || return 1
    grep -Eq "Machine: +$machine$" "$file.elf" || return 65
}
symbols() {
    # Include every defined non-local symbol, including data and weak aliases.
    readelf -W "$@" | awk '
      $1 ~ /^[0-9]+:$/ && $5 != "LOCAL" && $7 != "UND" {
        if ($4 != "FUNC" || $5 != "GLOBAL" || $6 != "DEFAULT") exit 1
        print $8
      }' | sort
}

amd64='Advanced Micro Devices X86-64'
for target in gcc-13 clang-18 arm64-objects; do
    if [[ $target == arm64-objects ]]; then
        machine=AArch64
        resource=$(clang-18 -print-resource-dir)
        cc=(clang-18 --target=aarch64-linux-gnu -ffreestanding -nostdinc -isystem "$resource/include")
        triple=$(clang-18 --target=aarch64-linux-gnu -dumpmachine)
        [[ $triple == aarch64*-linux-gnu ]] || exit 1
    else
        machine=$amd64
        cc=("$target")
        triple=$("$target" -dumpmachine)
        [[ $triple == x86_64*-linux-gnu ]] || exit 1
    fi
    echo "$target target=$triple" | tee -a "$out/targets"
    for mode in debug release; do
        dir="$out/$target-$mode"
        mkdir "$dir"
        if [[ $mode == debug ]]; then flags=(-O0 -g3); else flags=(-O2 -DNDEBUG); fi
        compile=("${cc[@]}" "${strict[@]}" "${flags[@]}")
        run "${compile[@]}" -fsyntax-only "$out/abi.c"
        objects=()
        for u in "${units[@]}"; do
            obj="$dir/cf_$u.o"
            run "${compile[@]}" -c "src/cf_$u.c" -o "$obj"
            check_elf "$machine" REL "$obj"
            objects+=("$obj")
        done
        symbols --syms "${objects[@]}" > "$dir/entries"
        diff -u "$out/exports" "$dir/entries"
        sha256sum "${objects[@]}" >> "$out/objects"
        if [[ $target == arm64-objects ]]; then
            # Insert one AMD64 member into an otherwise valid AArch64 input set.
            bad=("${objects[@]}")
            bad[2]="$out/clang-18-$mode/cf_lease.o"
            rc=0
            for obj in "${bad[@]}"; do
                check_elf "$machine" REL "$obj" || { rc=$?; break; }
            done
            test "$rc" = 65 && test "$obj" = "${bad[2]}" || exit 1
            echo "AArch64 $mode freestanding objects and ABI checked, AMD64 mix rejected ($rc). Native ARM64 E02 not run."
            continue
        fi
        link=("$target" -shared -nostartfiles -Wl,-z,defs,--fatal-warnings)
        run "${link[@]}" "${objects[@]}" -o "$dir/core.so"
        check_elf "$machine" DYN "$dir/core.so"
        symbols --dyn-syms "$dir/core.so" > "$dir/exported"
        diff -u "$out/exports" "$dir/exported"
        readelf -dW "$dir/core.so" > "$dir/dynamic"
        awk '/\(NEEDED\)/ {print $NF; if ($NF != "[libc.so.6]") exit 1}' "$dir/dynamic" > "$dir/needed"
        sha256sum "$dir/core.so" | tee -a "$out/objects"

        # Link one additional entry from the same source with a different name.
        run "${compile[@]}" -Dcf_use=cf_unregistered -c src/cf_use.c -o "$dir/extra.o"
        run "${link[@]}" "${objects[@]}" "$dir/extra.o" -o "$dir/extra.so"
        symbols --dyn-syms "$dir/extra.so" > "$dir/extra.entries"
        rc=0
        diff -u "$out/exports" "$dir/extra.entries" > "$dir/extra.diff" || rc=$?
        test "$rc" = 1
        grep -E '^[+-][^+-]' "$dir/extra.diff" | diff -u <(echo '+cf_unregistered') -
        echo "AMD64 $target $mode linked 6 units, 10 entries, ABI checked, extra entry rejected ($rc)"
    done
done
sha256sum --strict -c "$out/inputs"
sha256sum "$out"/{abi.c,commands,targets,toolchain,objects}
