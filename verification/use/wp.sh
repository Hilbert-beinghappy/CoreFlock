#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
export LC_ALL=C
source tools/verification/wp/env.sh
mkdir wp-results
src=src/cf_use.c
spec=verification/use/use.acsl
goals=verification/use/wp-goals.txt

# B emits one pure-function contract. No local preconditions may be added.
test -s "$spec"
test "$(grep -cE '/\*@|//@' "$src")" = 1
sed -n '/^\/\*@/,/^\*\/$/p' "$src" | diff -u "$spec" -
grep -Fx '/*@ assigns \nothing;' "$spec"
clauses=$(grep -c '^    ensures ' "$spec")
test "$clauses" -gt 0

clang-18 -std=c17 -Iinclude -Xclang -ast-dump -fsyntax-only "$src" > wp-results/ast
clang-18 -std=c17 -Iinclude -O0 -c "$src" -o wp-results/use.o
nm --defined-only wp-results/use.o | awk '$2=="t" || $2=="T"{print $2, $3}' > wp-results/functions
printf '%s\n' 'T cf_use' | diff -u - wp-results/functions
returns=$(grep -c ReturnStmt wp-results/ast)
calls=$(awk '/CallExpr/ {n++} END {print n+0}' wp-results/ast)
stores=$(awk '/BinaryOperator.* \047=\047|CompoundAssignOperator|UnaryOperator.*\047(\+\+|--)\047/ {n++}
              END {print n+0}' wp-results/ast)
echo "Use inventory: 1 function, $returns returns, $calls calls, $stores direct stores, $clauses postconditions"
test "$returns $calls $stores" = '4 0 0'

cat > wp-results/capture.sh <<'CPP'
set -euo pipefail
src=$1
dest=$2
shift 2
printf '%q ' gcc-13 -E -C "$@" "$src" > wp-results/preprocessor
gcc-13 -E -C "$@" "$src" -o "$dest"
cp "$dest" wp-results/use.i
CPP
args=(-machdep x86_64 -cpp-extra-args=-Iinclude -wp -wp-rte -wp-prover qed,z3
      -wp-par 3 -wp-timeout 15 -wp-fct cf_use
      -cpp-command 'bash wp-results/capture.sh %1 %2 %args' -cpp-frama-c-compliant)
printf '%q ' frama-c "${args[@]}" "$src" > wp-results/command
frama-c "${args[@]}" "$src" 2>&1 | tee wp-results/log
sha256sum wp-results/use.i
sed -nE 's/.* Goal (typed_cf_use_[^ ]+) : Valid.*/\1/p' wp-results/log | sort > wp-results/proved
if grep -Ei 'warning|unknown|timeout|failed|unproved|invalid' wp-results/log; then exit 1; fi
awk '/Proved goals:/ {if ($4 == 0 || $4 != $6) exit 1; complete++; print $4}
     END {if (complete != 1) exit 1}' wp-results/log > wp-results/total
test "$(wc -l < wp-results/proved)" -eq "$(cat wp-results/total)"
test "$(sort -u wp-results/proved | wc -l)" -eq "$(cat wp-results/total)"
test -s "$goals" || { echo 'Use WP inventory not approved' >&2; exit 1; }
diff -u "$goals" wp-results/proved
echo 'Use WP proved all registered obligations'
