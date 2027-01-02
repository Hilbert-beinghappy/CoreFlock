#!/bin/bash
set -euo pipefail
export LC_ALL=C
test "$(gcc-13 -dumpfullversion)" = 13.3.0
test "$(clang-18 -dumpversion)" = 18.1.3
sources=(worker/cf_{pair,hello,octets,service,pace,lane,window,authority,visit,progress,decision,chunk,receipt,decimal,touch,mapping}.c worker/resident.c tests/duplex/peer.c)
common=(-std=c17 -pthread -DCF_RESIDENT_TEST -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow
        -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common -Iworker -Itests/duplex)
mkdir -p duplex
for cc in gcc-13 clang-18; do
    args=("$cc")
    case "$(uname -m)" in
        aarch64)
            args+=(--sysroot="$PWD/sdk" -B"$PWD/sdk/usr/bin/")
            if [[ $cc == clang-18 ]]; then args+=(--gcc-toolchain="$PWD/sdk/usr"); fi
            machine='AArch64' ;;
        x86_64) machine='Advanced Micro Devices X86-64' ;;
        *) exit 1 ;;
    esac
    for mode in debug release; do
        flags=(-O0 -g3)
        if [[ $mode = release ]]; then flags=(-O2 -DNDEBUG); fi
        dest=duplex/$cc-$mode
        "${args[@]}" "${common[@]}" "${flags[@]}" "${sources[@]}" -o "$dest"
        "${args[@]}" "${common[@]}" "${flags[@]}" tests/duplex/page_fixture.c -o "$dest-pages"
        "$dest-pages" > "$dest-pages.log"
        diff -u tests/duplex/pages.txt "$dest-pages.log"
        cat "$dest-pages.log"
        "$dest-pages" requests > "$dest-requests"
        test "$(wc -l < "$dest-requests")" = 10240
        sha256sum "$dest-requests"
        "$dest-pages" ranges > "$dest-ranges"
        test "$(wc -l < "$dest-ranges")" = 200
        if [[ $dest = duplex/gcc-13-debug ]]; then
            cat "$dest-ranges"
        else
            cmp duplex/gcc-13-debug-ranges "$dest-ranges"
        fi
        readelf -hW "$dest" > "$dest.elf"
        grep -Eq "Machine: +$machine$" "$dest.elf"
        sha256sum "$dest"
        "$dest" --sparse-test > "$dest.sparse"
        test "$(grep -Fxc 'sparse 5 400 3 230 767' "$dest.sparse")" = 2
        test "$(grep -Fxc 'bytes=3808,10519728' "$dest.sparse")" = 1
        test "$(grep -Fxc 'bytes=3424,6313136' "$dest.sparse")" = 1
        "$dest" --route-test
        for invalid in "200000 200000 1 1 1 1" "100000 100000 60000 60000 0 1" \
                       "100000 100000 60000 60000 1 75001" "100000 100000 60000 060000 1 1"; do
            rc=0
            read -ra fields <<< "$invalid"
            "$dest" A 1 formal "${fields[@]}" || rc=$?
            test "$rc" = 2
        done
        rc=0
        "$dest" A 1 large-formal 40000 40000 160000 240001 1 1 || rc=$?
        test "$rc" = 2
        "$dest" --large-sequence-test > "$dest.large-sequence"
        "$dest" --large-stale-test > "$dest.large-stale"
        test "$(grep -Fxc 'sequence 4608 18433 idle' "$dest.large-sequence")" = 2
        test "$(grep -Fxc 'stale 3073 1537 stopped' "$dest.large-stale")" = 2
        "$dest" --sequence-test > "$dest.sequence"
        "$dest" --stale-sequence-test > "$dest.stale-sequence"
        test "$(grep -Fxc 'sequence 1152 4609 idle' "$dest.sequence")" = 2
        test "$(grep -Fxc 'stale 769 385 stopped' "$dest.stale-sequence")" = 2
        "$dest" --samples > "$dest.samples"
        awk '
          NR == 17 {if ($0 != "account 0 1 1 2103296 2103296 16 16") exit 1; next}
          NR % 2 {
            if (NF != 6 || $1 != "wait" || $2 != (NR+1)/2 || $3 != $2%2) exit 1
            for (i=4;i<=6;i++) if ($i !~ /^[0-9]+$/) exit 1
            data += $4
            control += $5
            total = $4+$5+$6
            next
          }
          NF != 8 || $1 != "object" || $2 != NR/2 || $4 != $2%2 {exit 1}
          total > ($8+1)*1000000 {exit 1}
          END {if (NR != 17 || !data || !control) exit 1}
        ' "$dest.samples"
        sha256sum "$dest.samples"
        "$dest" --before-test > "$dest.before"
        "$dest" --promise-eof-test > "$dest.promise-eof"
        "$dest" --publish-eof-test > "$dest.publish-eof"
        test "$(grep -Fxc 'quarantine 1 2 0 0' "$dest.promise-eof")" = 2
        test "$(grep -Fxc 'quarantine 3 3 1 0' "$dest.publish-eof")" = 2
        test "$(grep -Fxc 'bytes=3376,2106544' "$dest.promise-eof")" = 2
        test "$(grep -Fxc 'bytes=3392,2106544' "$dest.publish-eof")" = 2
        for fault in lost-promise lost-settlement; do
            "$dest" "--$fault-test" > "$dest.$fault"
            test "$(grep -Fxc "recovery $fault 1 1 4" "$dest.$fault")" = 2
            test "$(grep -Fxc 'bytes=3424,2106544' "$dest.$fault")" = 1
            test "$(grep -Fxc 'bytes=3408,2106544' "$dest.$fault")" = 1
        done
        "$dest" --prepared-test > "$dest.prepared"
        test "$(grep -Fxc 'abort 2 0 0 0' "$dest.before")" = 2
        test "$(grep -Fxc 'bytes=3280,3248' "$dest.before")" = 2
        test "$(grep -Fxc 'abort 4 2097152 0 0' "$dest.prepared")" = 2
        test "$(grep -Fxc 'bytes=3360,2106544' "$dest.prepared")" = 2
        "$dest" --half-test > "$dest.half"
        "$dest" --truncated-test > "$dest.truncated"
        test "$(grep -Fxc 'cut 514 1048576 1051648 0 0' "$dest.half")" = 2
        test "$(grep -Fxc 'cut 514 1048575 1051647 0 0' "$dest.truncated")" = 2
        test "$(grep -Fxc 'bytes=3264,1054896' "$dest.half")" = 1
        test "$(grep -Fxc 'bytes=3264,1054895' "$dest.truncated")" = 1
        for trace in "$dest.half" "$dest.truncated"; do
            test "$(grep -Fxc 'bytes=3280,3248' "$trace")" = 1
        done
        "$dest" --old-content-test > "$dest.content"
        test "$(grep -Fxc 'old-content 516 2 1 2097152 0 0' "$dest.content")" = 2
        test "$(grep -Fxc 'bytes=3344,2106544' "$dest.content")" = 1
        test "$(grep -Fxc 'bytes=3280,2106544' "$dest.content")" = 1
        "$dest" --old-version-test > "$dest.old"
        test "$(grep -Fxc 'old-version 516 2 1 48 0 0' "$dest.old")" = 2
        test "$(grep -Fxc 'bytes=3344,2106544' "$dest.old")" = 1
        test "$(grep -Fxc 'bytes=3280,3296' "$dest.old")" = 1
        "$dest" --wrong-page-test > "$dest.page"
        test "$(grep -Fxc 'wrong-page 514 511 2097152 0 0' "$dest.page")" = 2
        test "$(grep -Fxc 'bytes=3376,2106544' "$dest.page")" = 2
        "$dest" --corrupt-test > "$dest.corrupt"
        test "$(grep -Fxc 'corrupt 514 1 0 0' "$dest.corrupt")" = 2
        test "$(grep -Fxc 'bytes=3376,2106544' "$dest.corrupt")" = 2
        "${args[@]}" "${common[@]}" "${flags[@]}" worker/cf_{octets,service,pace,lane,window,authority,decision,chunk,receipt}.c tests/duplex/live.c -o "$dest-live"
        "$dest-live" > "$dest.binding"
        cmp tests/duplex/live.txt "$dest.binding"
        "${args[@]}" "${common[@]}" "${flags[@]}" worker/cf_{pair,hello,octets,service,pace,lane,window,authority,visit,progress,decision,chunk,receipt,decimal,touch,mapping}.c worker/resident.c tests/duplex/replay.c -o "$dest-replay"
        "$dest-replay" > "$dest.trace" 2> "$dest.err"
        test ! -s "$dest.err"
        cmp tests/duplex/expected.txt "$dest.trace"
        if [[ $machine = AArch64 ]]; then
            echo "PASS ARM64 $cc $mode duplex"
        else
            echo "PASS AMD64 $cc $mode duplex"
        fi
    done
done
