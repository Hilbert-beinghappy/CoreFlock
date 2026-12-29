#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
export LC_ALL=C
source tools/verification/wp/env.sh
mkdir wp-results
src=src/cf_bytes.c
spec=verification/bytes/bytes.acsl
goals=verification/bytes/wp-goals.txt

# Match both blocks byte for byte against B's executable specification.
test "$(grep -cE '/\*@|//@' "$src")" = 2
sed -n '/^\/\*@/,/^\*\/$/p' "$src" | diff -u "$spec" -
test "$(grep -c '^    complete behaviors;$' "$spec")" = 1
test "$(grep -c '^    disjoint behaviors;$' "$spec")" = 1
awk '$1=="behavior" {name=$2}
     $1=="assigns" && name {print name, $2; name=""}' "$spec" > wp-results/frames
diff -u - wp-results/frames <<'FRAMES'
denied: \nothing;
fetch: *readback;
store_b0: p->b0;
store_b1: p->b1;
store_b2: p->b2;
store_b3: p->b3;
erase: *p;
FRAMES

clang-18 -std=c17 -Iinclude -Xclang -ast-dump -fsyntax-only "$src" > wp-results/ast
clang-18 -std=c17 -Iinclude -O0 -c "$src" -o wp-results/bytes.o
nm --defined-only wp-results/bytes.o | awk '$2=="t" || $2=="T"{print $3}' > wp-results/functions
printf '%s\n' cf_access | diff -u - wp-results/functions
returns=$(grep -c ReturnStmt wp-results/ast)
stores=$(grep -cE "BinaryOperator.* '='" wp-results/ast)
calls=$(awk '/CallExpr/ {n++} END {print n+0}' wp-results/ast)
clauses=$(grep -c '^    ensures ' "$spec")
behaviors=$(grep -c '^    behavior ' "$spec")
echo "Bytes inventory: 1 function, $returns returns, $calls calls, $stores direct stores, $clauses postconditions, $behaviors behaviors"
test "$returns $calls $stores $clauses $behaviors" = '6 0 9 7 7'

cat > wp-results/capture.sh <<'CPP'
set -euo pipefail
src=$1
dest=$2
shift 2
printf '%q ' gcc-13 -E -C "$@" "$src" > wp-results/preprocessor
gcc-13 -E -C "$@" "$src" -o "$dest"
cp "$dest" wp-results/bytes.i
CPP
args=(-machdep x86_64 -cpp-extra-args=-Iinclude -wp -wp-rte -wp-prover qed,z3
      -wp-par 3 -wp-timeout 15 -wp-fct cf_access
      -cpp-command 'bash wp-results/capture.sh %1 %2 %args' -cpp-frama-c-compliant)
printf '%q ' frama-c "${args[@]}" "$src" > wp-results/command
frama-c "${args[@]}" "$src" 2>&1 | tee wp-results/log
sha256sum wp-results/bytes.i
sed -nE 's/.* Goal (typed_cf_access_[^ ]+) : Valid.*/\1/p' wp-results/log | sort > wp-results/proved
if grep -Ei 'warning|unknown|timeout|failed|unproved|invalid' wp-results/log; then exit 1; fi
awk '/Proved goals:/ {if ($4 == 0 || $4 != $6) exit 1; complete++; print $4}
     END {if (complete != 1) exit 1}' wp-results/log > wp-results/total
test "$(wc -l < wp-results/proved)" -eq "$(cat wp-results/total)"
test "$(sort -u wp-results/proved | wc -l)" -eq "$(cat wp-results/total)"
test -s "$goals" || { echo 'Bytes WP inventory not approved' >&2; exit 1; }
diff -u "$goals" wp-results/proved
echo 'Bytes WP proved all registered obligations'
