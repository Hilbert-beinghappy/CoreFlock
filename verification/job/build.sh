#!/bin/bash
set -euo pipefail
export LC_ALL=C
test "$(gcc-13 -dumpfullversion)" = 13.3.0
test "$(clang-18 -dumpversion)" = 18.1.3
common=(-std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow
        -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common -Iworker -Icli)
events=tests/job/events.txt
expected=tests/job/expected.txt
gcc-13 "${common[@]}" tests/job/owner.c -o job/owner
job/owner > job/context
test "$(wc -c < job/context)" = 2016
head -c 167 job/context > job/partial
printf 'x' > job/truncated
{ printf '\0'; head -1 "$events"; printf '%0129d' 0; head -2 "$events"; } > job/binary
{ sed -n '10p;10p' "$expected"; sed -n '2p' "$expected"; } > job/recovery
for cc in gcc-13 clang-18; do
    for mode in debug release; do
        flags=(-O0 -g3)
        if [[ $mode = release ]]; then flags=(-O2 -DNDEBUG); fi
        dest=job/$cc-$mode
        "$cc" "${common[@]}" "${flags[@]}" worker/cf_{decimal,admission,touch}.c cli/job.c -o "$dest"
        readelf -hW "$dest" > "$dest.elf"
        grep -Eq "Machine: +Advanced Micro Devices X86-64$" "$dest.elf"
        sha256sum "$dest"
        "$dest" 3<job/context < "$events" > "$dest.trace"
        cmp "$expected" "$dest.trace"
        "$dest" 3<job/context < job/binary > "$dest.binary"
        cmp job/recovery "$dest.binary"
        sed -n '2p' "$events" > job/submit
        for policy in approved mount image quota local expired; do
            job/owner "$policy" > job/fresh
            "$dest" 3<job/fresh < job/submit > "$dest.$policy"
            row=1
            if [[ $policy == approved ]]; then row=2; fi
            sed -n "${row}p" "$expected" | cmp - "$dest.$policy"
        done
        for bad in /dev/null job/partial job/context; do
            input=$events
            if [[ $bad == job/context ]]; then input=job/truncated; fi
            rc=0
            "$dest" 3<"$bad" < "$input" > "$dest.bad" || rc=$?
            test "$rc" = 2 && test ! -s "$dest.bad" || exit 1
        done
        "$cc" "${common[@]}" "${flags[@]}" tests/job/reconnect.c -o "$dest-client"
        timeout -k 1s 10s "$dest-client" "$dest" > "$dest.replies"
        for row in 2 5 4 3; do sed -n "${row}p" "$expected"; done | cmp - "$dest.replies"
        echo "PASS reconnect $cc $mode"
        echo "PASS AMD64 $cc $mode job"
    done
done
