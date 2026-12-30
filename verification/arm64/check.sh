#!/bin/bash
set -euo pipefail
source verification/arm64/sdk.sh
out=arm
mkdir "$out"
ref=verification/link/c.sh
sed -n "/^cat > .*<<'ABI'$/,/^ABI$/p" "$ref" | sed '1d;$d' > "$out/abi.c"
test -s "$out/abi.c"
sed -n '/^printf .*cf_access/,/cf_use > /p; /^strict=(/,/^amd64=/p' "$ref" > "$out/common"
source "$out/common"
clang-18 --target=x86_64-linux-gnu -ffreestanding -nostdinc -isystem "$(clang-18 -print-resource-dir)/include" "${strict[@]}" -c src/cf_lease.c -o mixed.o
check_elf "$amd64" REL mixed.o
for cc in gcc-13 clang-18; do
    [[ $("$cc" -dumpmachine) == aarch64*-linux-gnu ]]
    base=("$cc" --sysroot="$PWD/sdk" -B"$PWD/sdk/usr/bin/" "${strict[@]}")
    if [[ $cc == clang-18 ]]; then base+=(--gcc-toolchain="$PWD/sdk/usr"); fi
    for mode in debug release; do
        flags=(-O0 -g3)
        if [[ $mode == release ]]; then flags=(-O2 -DNDEBUG); fi
        compile=("${base[@]}" "${flags[@]}")
        "${compile[@]}" -fsyntax-only "$out/abi.c"
        objects=()
        for unit in slot range lease bytes cell use; do
            "${compile[@]}" -c src/cf_"$unit".c -o "$unit.o"
            check_elf AArch64 REL "$unit.o"
            objects+=("$unit.o")
        done
        symbols --syms "${objects[@]}" | diff -u "$out/exports" -
        rc=0
        for obj in slot.o range.o mixed.o bytes.o cell.o use.o; do
            check_elf AArch64 REL "$obj" || { rc=$?; break; }
        done
        test "$rc:$obj" = 65:mixed.o
        link=("${base[@]}" -shared -nostartfiles -Wl,-z,defs,--fatal-warnings)
        "${link[@]}" "${objects[@]}" -o core.so
        check_elf AArch64 DYN core.so
        symbols --dyn-syms core.so | diff -u "$out/exports" -
        "${compile[@]}" -Dcf_use=cf_unregistered -c src/cf_use.c -o extra.o
        "${link[@]}" "${objects[@]}" extra.o -o bad.so
        symbols --dyn-syms bad.so > actual
        { cat "$out/exports"; echo cf_unregistered; } | sort | diff -u - actual
        if cmp -s "$out/exports" actual; then exit 1; fi
        sha256sum core.so
        for s in ledger range lease bytes cell use fragment lifetime capacity swap views; do
            data=$s
            unit=$s
            case $s in
                ledger) unit=slot ;;
                swap|views) unit=bytes ;;
                cell) data=bytes ;;
                lifetime) unit=cell ;;
                fragment|capacity) unit=range ;;
            esac
            defs=()
            if [[ $unit != slot ]]; then defs+=("-DTEST_${unit^^}"); fi
            if "${compile[@]}" "${defs[@]}" -DBAD_ABI -fsyntax-only tests/ledger/detectors.c 2> err; then exit 1; fi
            grep -Fq "intentional $unit ABI mismatch" err
            "${compile[@]}" "${defs[@]}" tests/"$s"/replay.c ./core.so -o replay
            check_elf AArch64 DYN replay
            ./replay < tests/"$data"/events.txt > actual 2> err
            test ! -s err
            cmp tests/"$data"/expected.txt actual
            prefix="0 0 1 0"
            overflow=4294967296
            case $s in
                fragment) prefix="8388608 0 0" ;;
                capacity) prefix="0 0 1"; overflow=18446744073709551616 ;;
                range) overflow=18446744073709551616 ;;
                lifetime) prefix="0 0 0 1 0 0 3 2" ;;
                views) prefix="0 0 1 0 0 0 0" ;;
                lease|swap) prefix="0 0 1" ;;
                bytes|cell) prefix="0 0 1 0 0 0" ;;
                use) prefix="2 17 3 4 0 31 5 20 0 31 17 5 4 100 1" ;;
            esac
            for bad in '' "$prefix" "$prefix $overflow" "$prefix -1" "$prefix 1 2"; do
                rc=0
                ./replay <<< "$bad" > actual 2> err || rc=$?
                test "$rc" = 2
                test ! -s actual
                grep -Fxq 'invalid input at row 1' err
            done
            if [[ $s == swap ]]; then
                ./replay probe < tests/swap/events.txt > matrix 2> err
                test ! -s err
                test "$(wc -l < matrix)" = 5984
                sha256sum -c verification/swap/matrix.txt
            fi
            echo "PASS ARM64 $cc $mode $s"
        done
    done
done
echo 'COMPLETE native ARM64'
