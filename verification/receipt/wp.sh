#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
export LC_ALL=C
source tools/verification/wp/env.sh
mkdir wp-results
src=worker/cf_receipt.c
spec=verification/receipt/receipt.acsl
goals=verification/receipt/wp-goals.txt

sed -n '/^\/\*@/,/^\*\//p' "$src" | diff -u "$spec" -
clang-18 -std=c17 -Iworker -Xclang -ast-dump -fsyntax-only "$src" > wp-results/ast
clang-18 -std=c17 -Iworker -O0 -c "$src" -o wp-results/receipt.o
nm --defined-only wp-results/receipt.o | awk '$2=="t" || $2=="T"{print $3}' > wp-results/functions
printf '%s\n' cf_receipt_result | diff -u - wp-results/functions
returns=$(grep -c ReturnStmt wp-results/ast)
stores=$(awk "/BinaryOperator.* '='/{n++} END{print n+0}" wp-results/ast)
calls=$(awk '/CallExpr/ {n++} END {print n+0}' wp-results/ast)
clauses=$(grep -c '^      ensures ' "$spec")
behaviors=$(grep -c '^    behavior ' "$spec")
echo "Receipt inventory: 1 function, $returns returns, $calls calls, $stores direct stores, $clauses postconditions, $behaviors behaviors"
test "$returns $calls $stores $clauses $behaviors" = '3 0 0 3 3'

cat > wp-results/capture.sh <<'CPP'
set -euo pipefail
src=$1
dest=$2
shift 2
printf '%q ' gcc-13 -E -C "$@" "$src" > wp-results/preprocessor
gcc-13 -E -C "$@" "$src" -o "$dest"
cp "$dest" wp-results/receipt.i
CPP
args=(-machdep x86_64 -cpp-extra-args=-Iworker -wp -wp-rte -wp-prover qed,z3
      -wp-split -wp-par 3 -wp-timeout 15 -wp-fct cf_receipt_result
      -cpp-command 'bash wp-results/capture.sh %1 %2 %args' -cpp-frama-c-compliant)
printf '%q ' frama-c "${args[@]}" "$src" > wp-results/command
frama-c "${args[@]}" "$src" 2>&1 | tee wp-results/log
sha256sum wp-results/receipt.i
sed -nE 's/.* Goal (typed_cf_receipt_result_[^ ]+) : Valid.*/\1/p' wp-results/log | sort > wp-results/proved
if grep -Ei 'warning|unknown|timeout|failed|unproved|invalid' wp-results/log; then exit 1; fi
awk '/Proved goals:/ {if ($4 == 0 || $4 != $6) exit 1; complete++; print $4}
     END {if (complete != 1) exit 1}' wp-results/log > wp-results/total
test "$(wc -l < wp-results/proved)" -eq "$(cat wp-results/total)"
test "$(sort -u wp-results/proved | wc -l)" -eq "$(cat wp-results/total)"
cat wp-results/proved
test -s "$goals" || { echo 'Receipt WP inventory not approved' >&2; exit 1; }
diff -u "$goals" wp-results/proved
echo 'Receipt WP proved all registered obligations'
