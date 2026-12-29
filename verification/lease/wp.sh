#!/bin/bash
set -euo pipefail
export LC_ALL=C
source tools/verification/wp/env.sh
mkdir wp-results
src=src/cf_lease.c
spec=verification/lease/lease.acsl
sed -n '/^\/\*@ logic/,/^\*\//p; /^\/\*@ requires .*valid(s)/,/^\*\//p' "$src" | diff -u "$spec" -
clang-18 -std=c17 -Iinclude -Xclang -ast-dump -fsyntax-only "$src" > wp-results/ast
clang-18 -std=c17 -Iinclude -O0 -c "$src" -o wp-results/lease.o
nm --defined-only wp-results/lease.o | awk '$2=="t" || $2=="T"{print $3}' | sort > wp-results/functions
printf '%s\n' cf_lease_step lease_phase transfer_code | diff -u - wp-results/functions
returns=$(grep -c ReturnStmt wp-results/ast)
stores=$(grep -cE "BinaryOperator.* '='" wp-results/ast)
calls=$(grep -c CallExpr wp-results/ast)
clauses=$(grep -c 'ensures ' "$src")
echo "Lease inventory: 3 functions, $returns returns, $calls calls, $stores direct stores, $clauses postconditions"
test "$returns $calls $stores $clauses" = '27 2 6 7'
cat > wp-results/capture.sh <<'CPP'
set -euo pipefail
src=$1
dest=$2
shift 2
printf '%q ' gcc-13 -E -C "$@" "$src" > wp-results/preprocessor
gcc-13 -E -C "$@" "$src" -o "$dest"
cp "$dest" wp-results/lease.i
CPP
args=(-machdep x86_64 -cpp-extra-args=-Iinclude -wp -wp-rte -wp-prover qed,z3
      -wp-par 3 -wp-timeout 15 -wp-fct transfer_code,lease_phase,cf_lease_step
      -cpp-command 'bash wp-results/capture.sh %1 %2 %args' -cpp-frama-c-compliant)
printf '%q ' frama-c "${args[@]}" "$src" > wp-results/command
frama-c "${args[@]}" "$src" 2>&1 | tee wp-results/log
sha256sum wp-results/lease.i
if grep -Ei 'warning|unknown|timeout|failed|unproved|invalid' wp-results/log; then exit 1; fi
awk '/Proved goals:/ { if ($4 == 0 || $4 != $6) exit 1; complete++ }
     END { if (complete != 1) exit 1 }' wp-results/log
sed -nE 's/.* Goal (typed_[^ ]+) : Valid.*/\1/p' wp-results/log | sort > wp-results/proved
test -s verification/lease/wp-goals.txt
diff -u verification/lease/wp-goals.txt wp-results/proved
echo 'Lease WP proved all registered obligations'
