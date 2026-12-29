#!/bin/bash
set -euo pipefail
export LC_ALL=C
source tools/verification/wp/env.sh
mkdir range-wp
src=src/cf_range.c
contract=verification/range/range.acsl
goals=verification/range/wp-goals.txt
functions=(cf_add cf_align cf_carve cf_merge cf_mul)
sed -n '/^\/\*@/,/^\*\//p' "$src" | diff -u "$contract" -

clang-18 -std=c17 -Iinclude -Xclang -ast-dump -fsyntax-only "$src" > range-wp/ast
clang-18 -std=c17 -Iinclude -O0 -c "$src" -o range-wp/range.o
nm --defined-only range-wp/range.o | awk '$2=="t" || $2=="T"{print $3}' | sort > range-wp/functions
printf '%s\n' "${functions[@]}" | diff -u - range-wp/functions
returns=$(grep -c ReturnStmt range-wp/ast)
stores=$(grep -cE "BinaryOperator.* '='" range-wp/ast)
calls=$(grep -c CallExpr range-wp/ast)
clauses=$(grep -c 'ensures ' "$contract")
echo "Range inventory: 5 functions, $returns returns, $calls calls, $stores direct stores, $clauses postconditions"
test "$returns $calls $stores $clauses" = '11 2 5 20'

cat > range-wp/capture.sh <<'CPP'
set -euo pipefail
src=$1
dest=$2
shift 2
printf '%q ' gcc-13 -E -C "$@" "$src" > range-wp/preprocessor
gcc-13 -E -C "$@" "$src" -o "$dest"
cp "$dest" range-wp/range.i
CPP
args=(-machdep x86_64 -cpp-extra-args=-Iinclude -wp -wp-rte -wp-prover qed,z3
      -wp-par 3 -wp-timeout 15 -wp-fct cf_add,cf_mul,cf_align,cf_carve,cf_merge
      -cpp-command 'bash range-wp/capture.sh %1 %2 %args' -cpp-frama-c-compliant)
printf '%q ' frama-c "${args[@]}" "$src" > range-wp/command
frama-c "${args[@]}" "$src" 2>&1 | tee range-wp/log
sha256sum range-wp/range.i
sed -nE 's/.* Goal (typed_[^ ]+) : Valid.*/\1/p' range-wp/log | sort > range-wp/proved
if grep -Ei 'warning|unknown|timeout|failed|unproved|invalid' range-wp/log; then exit 1; fi
awk '/Proved goals:/ {
       if ($4 == 0 || $4 != $6) exit 1
       complete++
     }
     END { if (complete != 1) exit 1 }' range-wp/log

# Flip only the refusal frame on addition. A rejected UINT64_MAX + 1 must
# leave the output unchanged. Detect drift independently of solver status.
sed '0,/ensures .*result == 0 ==>/s/\*out == \\old(\*out);/*out != \\old(*out);/' \
  "$src" > range-wp/bad-frame.c
sed -n '/^\/\*@/,/^\*\//p' range-wp/bad-frame.c > range-wp/bad-frame.acsl
test "$(grep -Fc '*out != \old(*out);' range-wp/bad-frame.acsl)" = 1
if cmp -s range-wp/bad-frame.acsl "$contract"; then exit 1; fi
frama-c -machdep x86_64 -cpp-extra-args=-Iinclude -wp -wp-fct cf_add \
  -wp-prover qed,z3 -wp-timeout 3 range-wp/bad-frame.c > range-wp/bad-frame.log 2>&1
grep -E 'typed_cf_add_ensures_3 : (Unknown|Failed|Timeout|Invalid)' range-wp/bad-frame.log
awk '/Proved goals:/ {if ($6-$4 == 1) caught++} END{exit caught!=1}' range-wp/bad-frame.log
echo 'Range refusal mismatch caught by contract comparison'

test -s "$goals" || { echo 'Range WP inventory not approved' >&2; exit 1; }
diff -u "$goals" range-wp/proved
echo 'Range WP proved all registered obligations'
