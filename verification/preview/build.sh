#!/bin/bash
set -euo pipefail
export LC_ALL=C
test "$(gcc-13 -dumpfullversion)" = 13.3.0
test "$(clang-18 -dumpversion)" = 18.1.3
common=(-std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow
        -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common -Iworker)
events=tests/preview/events.txt
expected=tests/preview/expected.txt
gcc-13 "${common[@]}" tests/preview/owner.c -o preview/owner
preview/owner > preview/context
test "$(wc -c < preview/context)" = 3680
head -c 159 preview/context > preview/partial
printf 'x' > preview/truncated
{ printf '\0'; head -1 "$events"; printf '%0129d' 0; head -2 "$events"; } > preview/binary
{ sed -n '6p;6p' "$expected"; sed -n '2p' "$expected"; } > preview/recovery
for cc in gcc-13 clang-18; do
    for mode in debug release; do
        flags=(-O0 -g3)
        if [[ $mode = release ]]; then flags=(-O2 -DNDEBUG); fi
        dest=preview/$cc-$mode
        "$cc" "${common[@]}" "${flags[@]}" worker/cf_{decimal,admission}.c cli/preview.c -o "$dest"
        readelf -hW "$dest" > "$dest.elf"
        grep -Eq "Machine: +Advanced Micro Devices X86-64$" "$dest.elf"
        sha256sum "$dest"
        "$dest" 3<preview/context < "$events" > "$dest.trace"
        cmp "$expected" "$dest.trace"
        "$dest" 3<preview/context < preview/binary > "$dest.binary"
        cmp preview/recovery "$dest.binary"
        for bad in /dev/null preview/partial preview/context; do
            input=$events
            if [[ $bad == preview/context ]]; then input=preview/truncated; fi
            rc=0
            "$dest" 3<"$bad" < "$input" > "$dest.bad" || rc=$?
            test "$rc" = 2 && test ! -s "$dest.bad" || exit 1
        done
        echo "PASS AMD64 $cc $mode preview"
    done
done
