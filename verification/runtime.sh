#!/bin/bash
# Run once from a fresh batch on A. Keep command lines, outputs and statuses.
set -euo pipefail
export LC_ALL=C
ulimit -c 0
test "$(uname -sm)" = 'Linux x86_64'
mkdir runtime
fixture=tests/ledger/detectors.c
case "${1:-slot}" in
    session|record|resident|duplex|preview|job) unit=$1; suite=$1 ;;
    mapping) unit=mapping; suite=mapping; overflow=18446744073709551616; fixture=tests/mapping/detectors.c ;;
    octets) unit=octets; suite=octets; overflow=256; fixture=tests/octets/detectors.c ;;
    progress) unit=progress; suite=progress; overflow=4294967296; fixture=tests/progress/detectors.c ;;
    lane) unit=lane; suite=lane; overflow=4294967296; fixture=tests/lane/detectors.c ;;
    decision) unit=decision; suite=decision; overflow=4294967296; fixture=tests/decision/detectors.c ;;
    authority) unit=authority; suite=authority; overflow=4294967296; fixture=tests/authority/detectors.c ;;
    window) unit=window; suite=window; overflow=4294967296; fixture=tests/window/detectors.c ;;
    visit) unit=visit; suite=visit; overflow=4294967296; fixture=tests/visit/detectors.c ;;
    decimal) unit=decimal; suite=decimal; overflow=18446744073709551616; fixture=tests/decimal/detectors.c ;;
    admission) unit=admission; suite=admission; overflow=18446744073709551616; fixture=tests/admission/detectors.c ;;
    site) unit=site; suite=site; overflow=4294967296; fixture=tests/site/detectors.c ;;
    service) unit=service; suite=service; overflow=4294967296; fixture=tests/service/detectors.c ;;
    receipt) unit=receipt; suite=receipt; overflow=4294967296; fixture=tests/receipt/detectors.c ;;
    chunk) unit=chunk; suite=chunk; overflow=4294967296; fixture=tests/chunk/detectors.c ;;
    hello) unit=hello; suite=hello; overflow=4294967296; fixture=tests/hello/detectors.c ;;
    pair) unit=pair; suite=pair; overflow=4294967296; fixture=tests/pair/detectors.c ;;
    trial) unit=trial; suite=trial; overflow=4294967296; fixture=tests/trial/detectors.c ;;
    touch) unit=touch; suite=touch; overflow=4294967296; fixture=tests/touch/detectors.c ;;
    pace) unit=pace; suite=pace; overflow=4294967296; fixture=tests/pace/detectors.c ;;
    slot) unit=slot; suite=ledger; overflow=4294967296 ;;
    range) unit=range; suite=range; overflow=18446744073709551616 ;;
    swap|views) unit=bytes; suite=$1; overflow=4294967296 ;;
    fragment) unit=range; suite=fragment; overflow=4294967296 ;;
    capacity) unit=range; suite=capacity; overflow=18446744073709551616 ;;
    use) unit=use; suite=use; overflow=4294967296 ;;
    cell) unit=cell; suite=bytes; overflow=4294967296 ;;
    lifetime) unit=cell; suite=lifetime; overflow=4294967296 ;;
    bytes) unit=bytes; suite=bytes; overflow=4294967296 ;;
    lease) unit=lease; suite=lease; overflow=4294967296 ;;
    *) exit 64 ;;
esac
events="tests/$suite/events.txt"
expected="tests/$suite/expected.txt"
sources=("src/cf_$unit.c" "tests/$suite/replay.c")
if [[ $unit == cell ]]; then sources=(src/cf_cell.c src/cf_slot.c src/cf_bytes.c tests/cell/replay.c); fi
if [[ $suite == lifetime ]]; then sources=(src/cf_cell.c src/cf_slot.c src/cf_bytes.c src/cf_use.c tests/lifetime/replay.c); fi
if [[ $unit == bytes || $unit == use ]]; then sources+=(src/cf_slot.c); fi
common=(-std=c17 -pedantic-errors -Wall -Wextra -Werror -Wconversion -Wshadow
        -Wstrict-prototypes -Wmissing-prototypes -Wformat=2 -fno-common -Iinclude)
header="include/cf_$unit.h"
if [[ $unit == pace || $unit == mapping || $unit == touch || $unit == trial || $unit == pair || $unit == hello || $unit == chunk || $unit == service || $unit == site || $unit == admission || $unit == progress || $unit == lane || $unit == decision || $unit == authority || $unit == window || $unit == visit || $unit == decimal || $unit == receipt || $unit == octets ]]; then
    sources=("worker/cf_$unit.c" "tests/$unit/replay.c")
    header="worker/cf_$unit.h"
    common+=(-Iworker)
fi
if [[ $unit == session || $unit == duplex || $unit == record ]]; then
    sources=(worker/cf_{pair,hello,octets}.c tests/"$unit"/replay.c)
    events=/dev/null
    common+=(-Iworker)
fi
if [[ $unit == duplex ]]; then
    sources+=(worker/cf_decimal.c worker/cf_service.c worker/cf_pace.c worker/cf_lane.c worker/cf_window.c worker/cf_authority.c worker/cf_visit.c worker/cf_progress.c worker/cf_mapping.c worker/cf_touch.c worker/cf_decision.c worker/cf_chunk.c worker/cf_receipt.c worker/resident.c)
    common+=(-pthread -DCF_RESIDENT_TEST)
fi
if [[ $unit == resident ]]; then
    sources=(worker/cf_{service,octets}.c worker/resident.c tests/resident/replay.c)
    events=/dev/null
    common+=(-Iworker -DCF_RESIDENT_TEST)
fi
if [[ $unit == preview ]]; then
    sources=(worker/cf_admission.c worker/cf_decimal.c cli/preview.c)
    common+=(-Iworker)
fi
if [[ $unit == job ]]; then
    sources=(worker/cf_{admission,decimal,touch}.c cli/job.c)
    common+=(-Iworker)
fi
if [[ $unit == progress ]]; then sources+=(worker/cf_visit.c); fi
if [[ $unit != slot ]]; then common+=("-DTEST_${unit^^}"); fi

report() { printf '%s\n' "$*" | tee -a runtime/summary; }
fail() { report "FAIL $*"; exit 1; }
capture() {
    local prefix="runtime/$1"
    shift
    printf '%q ' "$@" > "$prefix.command"
    if "$@" > "$prefix.out" 2> "$prefix.err"; then rc=0; else rc=$?; fi
    echo "$rc" > "$prefix.status"
}
require_clean() {
    if (( rc != 0 )) || test -s "runtime/$1.err"; then
        cat "runtime/$1.err" >&2
        fail "$1 exit=$rc"
    fi
}
build() {
    local name=$1
    shift
    capture "$name.build" "$@" -o "runtime/$name"
    require_clean "$name.build"
}
check_trace() {
    require_clean "$1"
    diff -u "$expected" "runtime/$1.out" || fail "$1 trace differs"
    sha256sum "runtime/$1.out"
}

# The fixed session integration replay takes no input. Its two compiler
# builds and trace comparisons run in verification/session/build.sh.
if [[ $unit == job ]]; then
    test "$(wc -l < "$expected")" = 12
    sha256sum "${sources[@]}" cli/{frame,job,preview}.h "$events" "$expected" job/context | tee runtime/inputs
elif [[ $unit == preview ]]; then
    test "$(wc -l < "$expected")" = 23
    sha256sum "${sources[@]}" cli/preview.h "$events" "$expected" preview/context | tee runtime/inputs
elif [[ $unit == resident ]]; then
    test "$(wc -l < "$expected")" = 9
    sha256sum "${sources[@]}" worker/resident.h "$expected" | tee runtime/inputs
elif [[ $unit == session || $unit == duplex || $unit == record ]]; then
    rows=16
    if [[ $unit == duplex ]]; then rows=404; fi
    if [[ $unit == record ]]; then rows=54; fi
    test "$(wc -l < "$expected")" = "$rows"
    sha256sum "${sources[@]}" tests/session/binding.h "$expected" | tee runtime/inputs
else
test -s "$events" && test -s "$expected" || fail 'empty fixture'
test "$(wc -l < "$events")" = "$(wc -l < "$expected")" || fail 'incomplete trace'
sha256sum "${sources[@]}" "$header" "$fixture" "$events" "$expected" | tee runtime/inputs
for cc in gcc-13 clang-18; do
    "$cc" --version | tee "runtime/$cc.version"
    if [[ $cc == gcc-13 ]]; then version=$("$cc" -dumpfullversion); else version=$("$cc" -dumpversion); fi
    case "$cc:$version" in
        gcc-13:13.3.0|clang-18:18.1.3) ;;
        *) fail "$cc version mismatch" ;;
    esac
    capture "$cc.control" "$cc" "${common[@]}" -DBAD_ABI -fsyntax-only "$fixture"
    if (( rc == 0 )) || ! grep -Fq "intentional $unit ABI mismatch" "runtime/$cc.control.err"; then
        fail "$cc failed to reject a wrong ABI"
    fi
    for mode in debug release; do
        if [[ $mode == debug ]]; then flags=(-O0 -g3); else flags=(-O2 -DNDEBUG); fi
        name=$cc-$mode
        build "$name" "$cc" "${common[@]}" "${flags[@]}" "${sources[@]}"
        capture "$name" "runtime/$name" < "$events"
        check_trace "$name"
        report "E02 AMD64 $name PASS (ABI control rejected)"
    done
done

case_no=0
prefix="0 0 1 0"
if [[ $suite == mapping ]]; then prefix=$(head -1 "$events" | cut -d ' ' -f 1-19); fi
if [[ $suite == progress ]]; then prefix=$(head -1 "$events" | cut -d " " -f 1-10); fi
if [[ $suite == lane ]]; then prefix="1 21600000 1 30000 0 0 1"; fi
if [[ $suite == decision ]]; then prefix="8 9 8 9 1"; fi
if [[ $suite == authority ]]; then prefix="1 1 21600000 0 30000"; fi
if [[ $suite == window ]]; then prefix="384 1 1 1"; fi
if [[ $suite == visit ]]; then prefix="384 1 0"; fi
if [[ $suite == decimal ]]; then prefix=$(head -1 "$events" | cut -d ' ' -f 1-2); fi
if [[ $suite == admission ]]; then prefix=$(head -1 "$events" | cut -d ' ' -f 1-19); fi
if [[ $suite == site ]]; then prefix=$(head -1 "$events" | cut -d ' ' -f 1-23); fi
if [[ $suite == service ]]; then prefix=$(head -1 "$events" | cut -d ' ' -f 1-7); fi
if [[ $suite == receipt ]]; then prefix=$(head -1 "$events" | cut -d ' ' -f 1-9); fi
if [[ $suite == chunk ]]; then prefix=$(head -1 "$events" | cut -d ' ' -f 1-23); fi
if [[ $suite == hello ]]; then prefix=$(head -1 "$events" | cut -d ' ' -f 1-21); fi
if [[ $suite == pair ]]; then prefix=$(head -1 "$events" | cut -d ' ' -f 1-29); fi
if [[ $suite == trial ]]; then prefix="1 0"; fi
if [[ $suite == touch ]]; then prefix="1"; fi
if [[ $suite == pace ]]; then prefix="0 0 1 0 1"; fi
if [[ $suite == views ]]; then prefix="0 0 1 0 0 0 0"; fi
if [[ $suite == swap ]]; then prefix="0 0 1"; fi
if [[ $suite == fragment ]]; then prefix="8388608 0 0"; fi
if [[ $suite == capacity ]]; then prefix="0 0 1"; fi
if [[ $suite == lifetime ]]; then prefix="0 0 0 1 0 0 3 2"; fi
if [[ $unit == lease ]]; then prefix="0 0 1"; fi
if [[ $suite == bytes ]]; then prefix="0 0 1 0 0 0"; fi
if [[ $unit == use ]]; then prefix="2 17 3 4 0 31 5 20 0 31 17 5 4 100 1"; fi
for bad in '' "$prefix" "$prefix $overflow" "$prefix -1" "$prefix 1 2"; do
    name="invalid-$(( ++case_no ))"
    printf '%s\n' "$bad" > "runtime/$name.in"
    capture "$name" runtime/clang-18-release < "runtime/$name.in"
    (( rc == 2 )) && grep -q '^invalid input at row 1$' "runtime/$name.err" ||
        fail "$name malformed input accepted"
done

fi

# A high-entropy Linux layout can collide with TSan's shadow range.
# A retry is only for a documented pre-main runtime failure. Keep every log,
# require an actual tested run, and never alter ASLR, seccomp or test flags.
run_detector() {
    local name=$1 input=$2 attempt max_starts=48
    for ((attempt=1; attempt<=max_starts; ++attempt)); do
        if [[ ( $unit == preview || $unit == job ) && $input == "$events" ]]; then
            capture "$name" "runtime/$name" < "$input" 3<"$unit/context"
        else
            capture "$name" "runtime/$name" < "$input"
        fi
        if [[ $tool != thread || $rc == 0 ]] ||
           ! grep -Eq '^ThreadSanitizer: CHECK failed: tsan_platform_linux.cpp:[0-9]+ .*personality.*ADDR_NO_RANDOMIZE' "runtime/$name.err" ||
           test -s "runtime/$name.out" ||
           grep -Eq 'WARNING: ThreadSanitizer|SUMMARY: ThreadSanitizer' "runtime/$name.err"; then
            return 0
        fi
        for suffix in err out status; do
            mv "runtime/$name.$suffix" "runtime/$name.startup-$attempt.$suffix"
        done
        report "TSan pre-main layout conflict ($name attempt=$attempt exit=$rc)"
    done
    report "E05 TSan BLOCKED (no usable layout after $max_starts starts)"
    exit 77
}
for tool in address undefined leak thread; do
    case "$tool" in
        address) symbol=__asan_init; pattern='AddressSanitizer: heap-buffer-overflow'; want=81 ;;
        undefined) symbol=__ubsan_handle; pattern='runtime error: signed integer overflow'; want=82 ;;
        leak) symbol=__lsan_init; pattern='4 byte(s) leaked in 1 allocation(s)'; want=83 ;;
        thread) symbol=__tsan_init; pattern='ThreadSanitizer: data race'; want=84 ;;
    esac
    # Sanitizer runtimes can parse one another's common options.
    unset ASAN_OPTIONS UBSAN_OPTIONS LSAN_OPTIONS TSAN_OPTIONS
    case "$tool" in
        address) export ASAN_OPTIONS="detect_leaks=0:halt_on_error=1:exitcode=$want" ;;
        undefined) export UBSAN_OPTIONS="halt_on_error=1:exitcode=$want" ;;
        leak) export LSAN_OPTIONS="exitcode=$want" ;;
        thread) export TSAN_OPTIONS="halt_on_error=1:exitcode=$want" ;;
    esac
    env | grep -E '^(ASAN|LSAN|UBSAN|TSAN)_OPTIONS=' >> runtime/options
    flags=(clang-18 "${common[@]}" -g -O0 -fno-omit-frame-pointer "-fsanitize=$tool" -fno-sanitize-recover=all)
    if [[ $tool == thread ]]; then flags+=(-pthread); fi
    build "$tool" "${flags[@]}" "${sources[@]}"
    nm "runtime/$tool" | grep -F "$symbol" > "runtime/$tool.symbols" || fail "$tool runtime missing"
    if [[ ( $unit == session || $unit == duplex || $unit == record || $unit == resident || $unit == preview || $unit == job ) && $tool == thread ]]; then fixture=verification/race/control.c; fi
    build "$tool.control" "${flags[@]}" "-DBAD_${tool^^}" "$fixture"
    run_detector "$tool" "$events"
    check_trace "$tool"
    run_detector "$tool.control" /dev/null
    if (( rc != want )) || ! grep -Fq "$pattern" "runtime/$tool.control.err"; then
        cat "runtime/$tool.control.err" >&2
        fail "$tool control exit=$rc expected=$want"
    fi
    report "E05 $tool PASS (control exit=$rc, $pattern)"
done
echo "COMPLETE runtime ${1:-slot}"
