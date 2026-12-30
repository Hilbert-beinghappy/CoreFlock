#!/bin/bash
set -euo pipefail
source verification/arm64/sdk.sh
suite=$1
case "$suite" in
    library)
        bash verification/library/c.sh
        echo 'COMPLETE native ARM64'
        exit 0 ;;
    session|record|resident|duplex)
        bash "verification/$suite/build.sh"
        echo 'COMPLETE native ARM64'
        exit 0 ;;
    guest)
        bash verification/guest/build.sh
        for cc in gcc-13 clang-18; do
            for mode in debug release; do
                rc=0
                "guest/$cc-$mode" > actual 2> err || rc=$?
                test "$rc" = 20 && test ! -s actual && test ! -s err || exit 1
                echo "PASS ARM64 $cc $mode guest"
            done
        done
        echo 'COMPLETE native ARM64'
        exit 0 ;;
    mapping) export_name=cf_check_mapping; overflow=18446744073709551616; rows=34
             prefix=$(head -1 tests/mapping/events.txt | cut -d ' ' -f 1-19) ;;
    octets) export_name=$'cf_decode32\ncf_encode32'; overflow=256; rows=16; prefix='0 0 0 0' ;;
    service) export_name=cf_service_step; overflow=4294967296; rows=20
          prefix=$(head -1 tests/service/events.txt | cut -d ' ' -f 1-7) ;;
    receipt) export_name=cf_receipt_result; overflow=4294967296; rows=32
          prefix=$(head -1 tests/receipt/events.txt | cut -d ' ' -f 1-9) ;;
    chunk) export_name=cf_chunk_end; overflow=4294967296; rows=40
          prefix=$(head -1 tests/chunk/events.txt | cut -d ' ' -f 1-23) ;;
    hello) export_name=cf_hello_ready; overflow=4294967296; rows=40
          prefix=$(head -1 tests/hello/events.txt | cut -d ' ' -f 1-21) ;;
    pair) export_name=cf_pair_ready; overflow=4294967296; rows=48
          prefix=$(head -1 tests/pair/events.txt | cut -d ' ' -f 1-29) ;;
    trial) export_name=cf_trial; overflow=4294967296; prefix='1 0'; rows=40 ;;
    touch) export_name=cf_touch; overflow=4294967296; prefix='1'; rows=12 ;;
    pace) export_name=cf_permit; overflow=4294967296; prefix='0 0 1 0 1'; rows=22 ;;
    *) exit 64 ;;
esac
out=arm
mkdir "$out"
sed -n '/^strict=(/,/^amd64=/p' verification/link/c.sh > "$out/common"
source "$out/common"
test "$(wc -l < "tests/$suite/events.txt")" = "$rows"
test "$(wc -l < "tests/$suite/expected.txt")" = "$rows"
for cc in gcc-13 clang-18; do
    [[ $("$cc" -dumpmachine) == aarch64*-linux-gnu ]]
    base=("$cc" --sysroot="$PWD/sdk" -B"$PWD/sdk/usr/bin/" "${strict[@]}" -Iworker)
    if [[ $cc == clang-18 ]]; then base+=(--gcc-toolchain="$PWD/sdk/usr"); fi
    for mode in debug release; do
        flags=(-O0 -g3)
        if [[ $mode == release ]]; then flags=(-O2 -DNDEBUG); fi
        compile=("${base[@]}" "${flags[@]}")
        if "${compile[@]}" -DBAD_ABI -fsyntax-only "tests/$suite/detectors.c" 2> err; then exit 1; fi
        grep -Fq "intentional $suite ABI mismatch" err
        "${compile[@]}" -c "worker/cf_$suite.c" -o worker.o
        check_elf AArch64 REL worker.o
        symbols --syms worker.o | diff -u <(echo "$export_name") -
        "${compile[@]}" "tests/$suite/replay.c" worker.o -o replay
        check_elf AArch64 DYN replay
        sha256sum worker.o replay
        ./replay < "tests/$suite/events.txt" > actual 2> err
        test ! -s err
        cmp "tests/$suite/expected.txt" actual
        for bad in '' "$prefix" "$prefix $overflow" "$prefix -1" "$prefix 1 2"; do
            rc=0
            ./replay <<< "$bad" > actual 2> err || rc=$?
            test "$rc" = 2
            test ! -s actual
            grep -Fxq 'invalid input at row 1' err
        done
        echo "PASS ARM64 $cc $mode $suite"
    done
done
echo 'COMPLETE native ARM64'
