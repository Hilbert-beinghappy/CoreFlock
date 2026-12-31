#!/bin/bash
# Sourced by each C batch in its fresh A workspace. A child exit of zero
# is necessary but does not establish that it reached its final check.
set -euo pipefail
export LC_ALL=C

require_line() {
    test "$(grep -Fxc -- "$2" "$1")" = 1
}

check_build() {
    local binary="runtime/$1"
    test -f "$binary" && test -x "$binary" && test -s "$binary" || return 1
    test -s "$binary.build.command"
    printf '0\n' | cmp - "$binary.build.status"
    test -f "$binary.build.err" && test ! -s "$binary.build.err" || return 1
    sha256sum "$binary" >> runtime/binaries
}

check_runtime() {
    local target=$1 model=$2 suite=$3 cc name tag code pattern
    local oracle="tests/$suite/expected.txt"
    require_line runtime.log "COMPLETE runtime $target"
    test -s "$oracle"
    sha256sum --strict -c runtime/inputs > /dev/null
    for cc in gcc-13 clang-18; do
        printf '1\n' | cmp - "runtime/$cc.control.status"
        grep -Fq "intentional $model ABI mismatch" "runtime/$cc.control.err"
    done
    for name in gcc-13-debug gcc-13-release clang-18-debug clang-18-release \
                address undefined leak thread; do
        check_build "$name"
        printf '0\n' | cmp - "runtime/$name.status"
        test -f "runtime/$name.err"
        test ! -s "runtime/$name.err"
        cmp "$oracle" "runtime/$name.out"
        case "$name" in
            address) code=81; pattern='AddressSanitizer: heap-buffer-overflow' ;;
            undefined) code=82; pattern='runtime error: signed integer overflow' ;;
            leak) code=83; pattern='4 byte(s) leaked in 1 allocation(s)' ;;
            thread) code=84; pattern='ThreadSanitizer: data race' ;;
            *) require_line runtime.log "E02 AMD64 $name PASS (ABI control rejected)"; continue ;;
        esac
        check_build "$name.control"
        test -s "runtime/$name.symbols"
        for tag in "$name" "$name.control"; do
            grep -Fq -- "-fsanitize=$name" "runtime/$tag.build.command"
        done
        printf '%s\n' "$code" | cmp - "runtime/$name.control.status"
        grep -Fq "$pattern" "runtime/$name.control.err"
        require_line runtime.log "E05 $name PASS (control exit=$code, $pattern)"
    done
    for name in invalid-{1..5}; do
        printf '2\n' | cmp - "runtime/$name.status"
        printf 'invalid input at row 1\n' | cmp - "runtime/$name.err"
        test -f "runtime/$name.out"
        test ! -s "runtime/$name.out"
    done
    sha256sum runtime/binaries
}

check_bounded() {
    local model=$1 label=$1 entry name props hits proof cover
    local -a paths checks
    case "$model" in
        slot) paths=(bounded-results/run.*); checks=(step:55:14 recovery:50:9) ;;
        range) paths=(bounded-results/range.*); checks=(add:15:2 mul:21:7 align:18:6 carve:41:8 merge:17:4) ;;
        pace) paths=(pace-bounded); checks=(step:58:6) ;;
        mapping) paths=(mapping-bounded); checks=(step:212:6) ;;
        touch) paths=(touch-bounded); checks=(step:22:6) ;;
        octets) paths=(octets-bounded); checks=(step:14:6) ;;
        progress) paths=(progress-bounded); checks=(step:34:5) ;;
        lane) paths=(lane-bounded); checks=(step:12:5) ;;
        decision) paths=(decision-bounded); checks=(step:9:5) ;;
        authority) paths=(authority-bounded); checks=(step:12:5) ;;
        window) paths=(window-bounded); checks=(step:32:7) ;;
        visit) paths=(visit-bounded); checks=(step:28:5) ;;
        decimal) paths=(decimal-bounded); checks=(step:11:6) ;;
        admission) paths=(admission-bounded); checks=(step:46:22) ;;
        site) paths=(site-bounded); checks=(step:7:6) ;;
        service) paths=(service-bounded); checks=(step:8:6) ;;
        receipt) paths=(receipt-bounded); checks=(step:7:6) ;;
        chunk) paths=(chunk-bounded); checks=(step:8:6) ;;
        hello) paths=(hello-bounded); checks=(step:4:6) ;;
        pair) paths=(pair-bounded); checks=(step:4:6) ;;
        trial) paths=(trial-bounded); checks=(step:9:6) ;;
        bytes) label=byte; paths=(bytes-bounded); checks=(step:96:30) ;;
        lease) paths=(lease-bounded); checks=(step:156:22 recovery:158:4) ;;
        cell) paths=(cell-bounded); checks=(step:171:28 recovery:172:4) ;;
        use) paths=(use-bounded); checks=(step:57:26 pair:64:4) ;;
        *) return 1 ;;
    esac
    test "${#paths[@]}" = 1
    require_line bounded.log "CBMC $label checks complete"
    test -s "${paths[0]}/scope"
    sha256sum --strict -c "${paths[0]}/inputs" > /dev/null
    for entry in "${checks[@]}"; do
        IFS=: read -r name props hits <<< "$entry"
        proof="${paths[0]}/$name"
        cover="$proof-witnesses"
        if [[ $model == bytes || $model == pace || $model == mapping || $model == touch || $model == trial || $model == pair || $model == hello || $model == chunk || $model == service || $model == site || $model == admission || $model == progress || $model == lane || $model == decision || $model == authority || $model == window || $model == visit || $model == decimal || $model == receipt || $model == octets ]]; then cover="${paths[0]}/witnesses"; fi
        printf '0\n' | cmp - "$proof.exit"
        printf '0\n' | cmp - "$cover.exit"
        grep -Fq -- '--unwinding-assertions' "$proof.command"
        grep -Fq -- '--cover cover' "$cover.command"
        require_line "$proof.log" 'VERIFICATION SUCCESSFUL'
        grep -Eq "^\\*\\* 0 of $props failed " "$proof.log"
        grep -Eq "^\\*\\* $hits of $hits covered " "$cover.log"
    done
}

check_wp() {
    local model=$1 dir=wp-results src=$1 goals=verification/$1/wp-goals.txt total
    case "$model" in
        slot) goals=verification/wp-goals.txt ;;
        range) dir=range-wp ;;
        cell) src=controller ;;
    esac
    test -s "$dir/$model.o"
    test -s "$dir/$src.i"
    test -s "$dir/command"
    test -s "$dir/ast"
    test -s "$goals"
    cmp "$goals" "$dir/proved"
    total=$(wc -l < "$goals")
    test "$(sort -u "$dir/proved" | wc -l)" -eq "$total"
    awk -v n="$total" '/Proved goals:/ {if ($4!=n || $6!=n) exit 1; done++}
        END {if (done!=1) exit 1}' "$dir/log"
    if [[ $model == slot || $model == range ]]; then
        require_line wp.log "FRAME CONTROL $model confirmed by contract difference and execution"
        test -s "$dir/bad-frame.diff"
        test -s "$dir/witness.out"
    fi
    if [[ $model == slot ]]; then
        require_line wp.log 'WP proved all scheduled obligations'
    else
        require_line wp.log "${model^} WP proved all registered obligations"
    fi
}

# A solver timeout is not a counterexample. Require an exact single-clause
# difference and replay the concrete refusal witness against that very file.
check_bad_frame() {
    local model=$1 dir=$2 spec=$3 driver input expected goal rc=0 status binary
    case "$model" in
        slot)
            driver=tests/ledger/replay.c
            input='0 0 1 0 5'
            expected='0 0 0 0 0 0 0 0 0 8 0 0 0 0'
            goal=typed_cf_step_ensures_3
            sed 's/s->used !=/s->used ==/' "$dir/bad-frame.acsl" | cmp - "$spec"
            ;;
        range)
            driver=tests/range/replay.c
            input='0 18446744073709551615 1 0 0'
            expected='0 41 42 43 44 45 46'
            goal=typed_cf_add_ensures_3
            sed 's/\*out != \\old(\*out);/*out == \\old(*out);/' "$dir/bad-frame.acsl" | cmp - "$spec"
            ;;
        *) return 1 ;;
    esac
    diff -U0 "$spec" "$dir/bad-frame.acsl" > "$dir/bad-frame.diff" || rc=$?
    test "$rc" = 1
    test "$(grep -c '^-[^-]' "$dir/bad-frame.diff")" = 1
    test "$(grep -c '^+[^+]' "$dir/bad-frame.diff")" = 1
    status=$(awk -v goal="$goal" '
        / Goal / && $0 !~ / : Valid( |$)/ {
            if ($0 !~ (" Goal " goal " : (Timeout|Unknown|Invalid)( |$)")) exit 1
            split($0, fields, " : "); split(fields[2], result, " ")
            print result[1]; flagged++
        }
        /Proved goals:/ {if ($6-$4 != 1 || $4 < 1) exit 1; totals++}
        END {if (flagged!=1 || totals!=1) exit 1}
    ' "$dir/bad-frame.log")
    case "$status" in
        Invalid) echo "Negative WP $goal invalid" ;;
        Timeout|Unknown) echo "Negative WP $goal INCONCLUSIVE ($status)" ;;
        *) return 1 ;;
    esac
    binary="$dir/witness"
    test ! -e "$binary"
    local -a cmd=(gcc-13 -std=c17 -pedantic-errors -Wall -Wextra -Werror -O2 -Iinclude
                  "$dir/bad-frame.c" "$driver" -o "$binary")
    printf '%q ' "${cmd[@]}" > "$dir/witness.command"
    "${cmd[@]}"
    test -f "$binary" && test -s "$binary" && test -x "$binary" || return 1
    printf '%s\n' "$input" > "$dir/witness.in"
    rc=0
    timeout 10s "$binary" < "$dir/witness.in" > "$dir/witness.out" 2> "$dir/witness.err" || rc=$?
    echo "$rc" > "$dir/witness.exit"
    test "$rc" = 0
    test ! -s "$dir/witness.err"
    printf '%s\n' "$expected" | diff -u - "$dir/witness.out"
    sha256sum "$driver" "$dir"/bad-frame.{c,acsl,diff,log} "$binary" "$binary".{command,in,out,err,exit} > "$dir/frame.evidence"
    sha256sum "$dir/frame.evidence"
    echo "FRAME CONTROL $model confirmed by contract difference and execution"
}

check_mutations() {
    local model=$1 name
    local -a paths controls
    case "$model" in
        slot) paths=(mutations); controls=(uncharged rollback adjacent stale) ;;
        range) paths=(range-controls.*); controls=(add-refusal-write mul-wrap align-already
            carve-overlap carve-exact-fit merge-overlap merge-gap) ;;
        lease) paths=(lease-controls.*); controls=(stale-boot stale-gen no-evidence blocked-drain
            expired-receipt reopen uncharged wrap unverified early-free lost-reboot) ;;
        bytes) paths=(bytes-controls.*); controls=(retained-padding read-past-used write-past-used
            missing-sequence missing-generation early-wipe isolated-wipe refusal-readback wrong-lane adjacent-wipe) ;;
        cell) paths=(cell-controls.*); controls=(unguarded-clear stale-wipe fabricated-wipe lost-wipe refusal-consumes) ;;
        use) paths=(use-controls); controls=(expired-retention cold-eviction false-cache missing-grant
            deadline uncertain wrong-size wrong-slot wrong-owner stale-generation stale-revision) ;;
        *) return 1 ;;
    esac
    test "${#paths[@]}" = 1
    require_line mutations.log "COMPLETE mutations $model"
    grep '^CONTROL ' mutations.log > mutations.checked
    printf 'CONTROL %s\n' "${controls[@]}" | diff -u - mutations.checked
    for name in "${controls[@]}"; do
        test -s "${paths[0]}/$name.command"
        test -s "${paths[0]}/$name.exit"
    done
    test -s "${paths[0]}/evidence"
    sha256sum --strict -c "${paths[0]}/inputs" > /dev/null
}

run_gate() {
    local target=$1 model=$2 suite=$3 gate=$4 dir=verification
    local -a args=()
    if [[ $gate == runtime ]]; then
        args=("$target")
    elif [[ $model != slot ]]; then
        dir="verification/$model"
    fi
    test -s "$dir/$gate.sh"
    bash -euo pipefail "$dir/$gate.sh" "${args[@]}" > "$gate.log" 2>&1
    case "$gate" in
        runtime) check_runtime "$target" "$model" "$suite" ;;
        bounded) check_bounded "$model" ;;
        wp) check_wp "$model" ;;
        mutations) check_mutations "$model" ;;
    esac
    echo "CHECKED $target $gate"
}

run_gates() {
    local target=$1 model=$1 suite=$1 gate i rc result=0
    local -a pids=() gates=(runtime bounded wp mutations)
    case "$target" in
        slot) suite=ledger ;;
        cell) suite=bytes ;;
        swap|views) model=bytes; gates=(runtime bounded wp) ;;
        capacity|fragment) model=range; gates=(runtime bounded wp) ;;
        lifetime) model=cell; gates=(runtime) ;;
        bytes|range|lease|use) ;;
        *) return 64 ;;
    esac
    for gate in "${gates[@]}"; do
        : > "$gate.log"
        run_gate "$target" "$model" "$suite" "$gate" > "$gate.audit" 2>&1 &
        pids+=("$!")
    done
    for i in "${!gates[@]}"; do
        gate=${gates[$i]}
        rc=0
        wait "${pids[$i]}" || rc=$?
        cat "$gate.log" "$gate.audit"
        if ((rc == 0)) && ! grep -Fxq "CHECKED $target $gate" "$gate.audit"; then rc=1; fi
        printf 'GATE %s exit=%d\n' "$gate" "$rc"
        if ((rc)); then result=1; fi
    done
    if ((result)); then return "$result"; fi
    echo "COMPLETE C $target"
}
