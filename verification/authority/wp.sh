#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
export LC_ALL=C
source tools/verification/wp/env.sh
mkdir wp-results
src=worker/cf_authority.c
spec=verification/authority/authority.acsl
goals=verification/authority/wp-goals.txt

sed -n '/^\/\*@/,/^\*\//p' "$src" | diff -u "$spec" -
clang-18 -std=c17 -Iworker -Xclang -ast-dump -fsyntax-only "$src" > wp-results/ast
clang-18 -std=c17 -Iworker -O0 -c "$src" -o wp-results/authority.o
nm --defined-only wp-results/authority.o | awk '$2=="t" || $2=="T"{print $3}' > wp-results/functions
printf '%s\n' cf_authority | diff -u - wp-results/functions
returns=$(grep -c ReturnStmt wp-results/ast)
stores=$(awk "/BinaryOperator.* '='/{n++} END{print n+0}" wp-results/ast)
calls=$(awk '/CallExpr/ {n++} END {print n+0}' wp-results/ast)
clauses=$(grep -c '^      ensures ' "$spec")
behaviors=$(grep -c '^    behavior ' "$spec")
echo "Authority inventory: 1 function, $returns returns, $calls calls, $stores direct stores, $clauses postconditions, $behaviors behaviors"
test "$returns $calls $stores $clauses $behaviors" = '2 0 0 2 2'

cat > wp-results/capture.sh <<'CPP'
set -euo pipefail
src=$1
dest=$2
shift 2
printf '%q ' gcc-13 -E -C "$@" "$src" > wp-results/preprocessor
gcc-13 -E -C "$@" "$src" -o "$dest"
cp "$dest" wp-results/authority.i
CPP
args=(-machdep x86_64 -cpp-extra-args=-Iworker -wp -wp-rte -wp-prover qed,z3
      -wp-split -wp-par 3 -wp-timeout 15 -wp-fct cf_authority
      -cpp-command 'bash wp-results/capture.sh %1 %2 %args' -cpp-frama-c-compliant)
printf '%q ' frama-c "${args[@]}" "$src" > wp-results/command
frama-c "${args[@]}" "$src" 2>&1 | tee wp-results/log
sha256sum wp-results/authority.i
sed -nE 's/.* Goal (typed_cf_authority_[^ ]+) : Valid.*/\1/p' wp-results/log | sort > wp-results/proved
if grep -Ei 'warning|unknown|timeout|failed|unproved|invalid' wp-results/log; then exit 1; fi
awk '/Proved goals:/ {if ($4 == 0 || $4 != $6) exit 1; complete++; print $4}
     END {if (complete != 1) exit 1}' wp-results/log > wp-results/total
test "$(wc -l < wp-results/proved)" -eq "$(cat wp-results/total)"
test "$(sort -u wp-results/proved | wc -l)" -eq "$(cat wp-results/total)"
cat wp-results/proved
test -s "$goals" || { echo 'Authority WP inventory not approved' >&2; exit 1; }
diff -u "$goals" wp-results/proved
echo 'Authority WP proved all registered obligations'
