#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
export LC_ALL=C
source tools/verification/wp/env.sh
mkdir wp-results
src=src/cf_cell.c
spec=verification/cell/cell.acsl
goals=verification/cell/wp-goals.txt

# WP uses the contracts of the independently checked slot and byte kernels.
# Pin the implementations, declarations and contracts from those runs.
cat > wp-results/dependencies <<'HASHES'
b423067a9b2f50ec14c298735f5002574e2136003b6b44711916d28734a8dc95  src/cf_slot.c
d52b95894cdb3c316dc930886bd96d844d577ec2ad938f583c5000ccb40fd11a  include/cf_slot.h
91b1bb7f5b3cfc25108f3a5e8500e563e29071b3405150f64f10e9fbc4beef58  verification/slot.acsl
9b6fc2deec918252d73480e5a62284f4e470ffe06544a0d769a45c6c9a4ed601  src/cf_bytes.c
5e0facc61ff27789d81dbf618e0a315a3f6d38eedbe3b2ee158be23f6f6e9dba  include/cf_bytes.h
b780329ca5ee46c2b79931036ec77b239ee4c4c12238da813972a3faf58b4501  verification/bytes/bytes.acsl
HASHES
sha256sum --strict -c wp-results/dependencies
check_contract() {
    test "$(grep -cE '/\*@|//@' "$1")" = "$3"
    sed -n '/^\/\*@/,/^\*\/$/p' "$1" | diff -u "$2" -
}
check_contract src/cf_slot.c verification/slot.acsl 4
check_contract src/cf_bytes.c verification/bytes/bytes.acsl 2
check_contract "$src" "$spec" 1
test "$(grep -c '^    complete behaviors;$' "$spec")" = 1
test "$(grep -c '^    disjoint behaviors;$' "$spec")" = 1
sed -n -e 's/^    behavior \(.*\)$/\1/p' -e 's/^        assigns \(.*\)$/\1/p' "$spec" |
    paste -d ' ' - - | sort > wp-results/frames
diff -u - wp-results/frames <<'FRAMES'
blocked: \nothing;
control: c->slot, c->wiped;
data: c->payload, c->wiped, *readback;
FRAMES

# Inspect the real controller translation unit independently of the WP input.
clang-18 -std=c17 -Iinclude -Xclang -ast-dump -fsyntax-only "$src" > wp-results/ast
clang-18 -std=c17 -Iinclude -O0 -c "$src" -o wp-results/cell.o
nm --defined-only wp-results/cell.o | awk '$2=="t" || $2=="T"{print $3}' > wp-results/functions
printf '%s\n' cf_cell_step | diff -u - wp-results/functions
nm --undefined-only wp-results/cell.o | awk '$1=="U" && $2~/^cf_/{print $2}' | sort > wp-results/imports
printf '%s\n' cf_access cf_step | diff -u - wp-results/imports
returns=$(grep -c ReturnStmt wp-results/ast)
calls=$(grep -c CallExpr wp-results/ast)
stores=$(grep -cE "BinaryOperator.* '='" wp-results/ast)
clauses=$(grep -c '^    ensures ' "$spec")
behaviors=$(grep -c '^    behavior ' "$spec")
echo "Cell inventory: 1 function, $returns returns, $calls calls, $stores direct stores, $clauses postconditions, $behaviors behaviors"
test "$returns $calls $stores $clauses $behaviors" = '4 2 2 12 3'
awk '
  /CallExpr/ {
    if ((getline) <= 0 || !/ImplicitCastExpr.*<FunctionToPointerDecay>/) exit 1
    if ((getline) <= 0 || !/DeclRefExpr.* Function /) exit 1
    if (/\047cf_step\047/) step++
    if (/\047cf_access\047/) access++
  }
  /BinaryOperator.* \047=\047/ {
    if ((getline) <= 0 || !/MemberExpr.* ->wiped /) exit 1
    wiped++
  }
  /CompoundAssignOperator|UnaryOperator.*\047(\+\+|--)\047/ {exit 1}
  END {if (step != 1 || access != 1 || wiped != 2) exit 1}
' wp-results/ast

# Only Frama-C sees this concatenation. Keep every source byte and insert one
# newline at each boundary so both callee contracts precede their use.
unit=wp-results/controller.c
{ cat src/cf_slot.c; printf '\n'; cat src/cf_bytes.c; printf '\n'; cat "$src"; } > "$unit"
cat > wp-results/capture.sh <<'CPP'
set -euo pipefail
src=$1
dest=$2
shift 2
printf '%q ' gcc-13 -E -C "$@" "$src" > wp-results/preprocessor
gcc-13 -E -C "$@" "$src" -o "$dest"
cp "$dest" wp-results/controller.i
CPP
args=(-machdep x86_64 -cpp-extra-args=-Iinclude -wp -wp-rte -wp-prover qed,z3
      -wp-par 3 -wp-timeout 15 -wp-fct cf_cell_step
      -cpp-command 'bash wp-results/capture.sh %1 %2 %args' -cpp-frama-c-compliant)
printf '%q ' frama-c "${args[@]}" "$unit" > wp-results/command
frama-c "${args[@]}" "$unit" 2>&1 | tee wp-results/log
sha256sum "$unit" wp-results/controller.i
sed -nE 's/.* Goal (typed_cf_cell_step_[^ ]+) : Valid.*/\1/p' wp-results/log | sort > wp-results/proved
if grep -Ei 'warning|unknown|timeout|failed|unproved|invalid' wp-results/log; then exit 1; fi
awk '/Proved goals:/ {if ($4 == 0 || $4 != $6) exit 1; complete++; print $4}
     END {if (complete != 1) exit 1}' wp-results/log > wp-results/total
test "$(wc -l < wp-results/proved)" -eq "$(cat wp-results/total)"
test "$(sort -u wp-results/proved | wc -l)" -eq "$(cat wp-results/total)"
test -s "$goals" || { echo 'Cell WP inventory not approved' >&2; exit 1; }
diff -u "$goals" wp-results/proved
echo 'Cell WP proved all registered obligations'
