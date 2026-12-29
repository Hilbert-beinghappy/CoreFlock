#!/bin/bash
set -euo pipefail
export LC_ALL=C
source tools/verification/wp/env.sh
mkdir wp-results
sed -n '/^\/\*@/,/^\*\//p' src/cf_slot.c | diff -u verification/slot.acsl -
# Count definitions, exits, calls and commits in the audited translation unit.
clang-18 -std=c17 -Iinclude -Xclang -ast-dump -fsyntax-only src/cf_slot.c > wp-results/ast
clang-18 -std=c17 -Iinclude -O0 -c src/cf_slot.c -o wp-results/slot.o
nm --defined-only wp-results/slot.o | awk '$2=="t" || $2=="T"{print $3}' | sort > wp-results/functions
printf '%s\n' cf_step destination valid_tag | diff -u - wp-results/functions
test "$(grep -c ReturnStmt wp-results/ast)" -eq 23
test "$(grep -cE "BinaryOperator.* '='" wp-results/ast)" -eq 1
test "$(grep -c CallExpr wp-results/ast)" -eq 2
test "$(grep -c 'ensures ' verification/slot.acsl)" -eq 7
echo 'Inventory: 3 functions, 23 returns, 2 calls, 1 commit, 7 postconditions'
cat > wp-results/capture.sh <<'CPP'
set -euo pipefail
src=$1
dest=$2
shift 2
printf '%q ' gcc-13 -E -C "$@" "$src" > wp-results/preprocessor
gcc-13 -E -C "$@" "$src" -o "$dest"
cp "$dest" wp-results/slot.i
CPP
args=(-machdep x86_64 -cpp-extra-args=-Iinclude -wp -wp-rte -wp-prover qed,z3
      -wp-par 3 -wp-timeout 15 -wp-fct destination,valid_tag,cf_step)
printf '%q ' frama-c "${args[@]}" -cpp-command 'bash wp-results/capture.sh %1 %2 %args' -cpp-frama-c-compliant src/cf_slot.c > wp-results/command
frama-c "${args[@]}" -cpp-command 'bash wp-results/capture.sh %1 %2 %args' -cpp-frama-c-compliant src/cf_slot.c 2>&1 | tee wp-results/log
awk '/Proved goals:/ {
       if ($4 != 73 || $4 != $6) exit 1
       complete++
     }
     END { if (complete != 1) exit 1 }' wp-results/log
sha256sum wp-results/slot.i
sed -nE 's/.* Goal (typed_[^ ]+) : Valid.*/\1/p' wp-results/log | sort > wp-results/proved
diff -u verification/wp-goals.txt wp-results/proved
for fn in destination valid_tag cf_step; do
    grep -Eq "_${fn}_ensures" wp-results/log
done
if grep -Ei 'warning|unknown|timeout|failed|unproved|invalid' wp-results/log; then exit 1; fi
echo 'WP proved all scheduled obligations'
# This variant lies about one field of the rejection frame. First the
# Lean-to-ACSL comparison must reject it, then WP must leave that goal open.
sed '/ensures .*result == 0 ==>/s/s->used ==/s->used !=/' src/cf_slot.c > wp-results/bad-frame.c
if cmp -s wp-results/bad-frame.c src/cf_slot.c; then exit 1; fi
sed -n '/^\/\*@/,/^\*\//p' wp-results/bad-frame.c > wp-results/bad-frame.acsl
if cmp -s wp-results/bad-frame.acsl verification/slot.acsl; then exit 1; fi
frama-c -machdep x86_64 -cpp-extra-args=-Iinclude -wp -wp-fct cf_step \
  -wp-prover qed,z3 -wp-timeout 3 wp-results/bad-frame.c > wp-results/bad-frame.log 2>&1
grep -E 'typed_cf_step_ensures_3 : (Unknown|Failed|Timeout|Invalid)' wp-results/bad-frame.log
awk '/Proved goals:/ {if ($6-$4 == 1) caught++} END{exit caught!=1}' wp-results/bad-frame.log
echo 'E03 refusal mismatch caught by contract comparison (see Ledger.refusalWitness)'
