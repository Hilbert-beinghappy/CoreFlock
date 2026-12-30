#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Ledger.lean Bridge.lean Main.lean Range.lean RangeMain.lean RangeBridge.lean RangeRules.lean)
if grep -Enw 'sorry|admit|sorryAx|axiom|unsafe|native_decide|implemented_by|extern|run_tac|run_cmd|trustCompiler|set_option|partial|opaque' "${sources[@]}"; then
  echo 'Unexpected trust boundary' >&2
  exit 1
else
  test "$?" = 1 || exit 1
fi
awk '$1=="namespace"{ns=$2} $1=="theorem"{print ns "." $2}' "${sources[@]}" > found
test -s found
test "$(sort -u found | wc -l)" -eq "$(wc -l < found)"
test "$(grep -Ewc 'theorem|lemma' "${sources[@]}" -h | awk '{n+=$1}END{print n}')" -eq "$(wc -l < found)"
diff -u ../verification/theorems.txt found
lake build
test -s .lake/build/lib/lean/Ledger.olean
test -s .lake/build/lib/lean/Range.olean
{ echo 'import Bridge'; echo 'import RangeBridge'; sed 's/^/#print axioms /' found; } > Audit.lean
lake env lean -DwarningAsError=true Audit.lean > audit.log
cat audit.log
awk '
  NR==FNR {need["\047" $0 "\047"]=1; next}
  !($1 in need) {exit 1}
  {delete need[$1]}
  / does not depend on any axioms$/ {next}
  / depends on axioms: \[/ {
    sub(/^.*\[/, ""); sub(/\]$/, ""); gsub(/,/, "")
    for (i=1;i<=NF;i++) if ($i!="propext" && $i!="Quot.sound" && $i!="Classical.choice") exit 1
    next
  }
  {exit 1}
  END {for (x in need) exit 1}
' found audit.log
printf 'import Ledger\nopen Ledger\ntheorem early : (step ⟨5,1,1,3⟩ ⟨8,1,1,0⟩).phase = 0 := by rfl\n' > Negative.lean
if lake env lean -DwarningAsError=true Negative.lean > negative.log 2>&1; then exit 1; fi
grep -E 'rfl.*failed|not definitionally equal' negative.log
.lake/build/bin/ledger ../tests/ledger/events.txt > observed
test "$(wc -l < observed)" -eq "$(wc -l < ../tests/ledger/events.txt)"
awk 'NF!=14 || $10+$11+$12+$13+$14!=8 {exit 1} $1==1{a++} $1==0{r++} END{if(!a||!r)exit 1}' observed
diff -u ../tests/ledger/expected.txt observed
echo TRACE-BEGIN
cat observed
echo TRACE-END
echo RULES-BEGIN
.lake/build/bin/ledger --acsl
echo RULES-END
sha256sum "${sources[@]}" ../tests/ledger/events.txt observed
printf 'import Range\nopen Range\ntheorem badSum : checkedAdd max64 1 = some 0 := by rfl\n' > Overflow.lean
if lake env lean -DwarningAsError=true Overflow.lean > overflow.log 2>&1; then exit 1; fi
grep -E 'rfl.*failed|not definitionally equal' overflow.log
lake env lean -DwarningAsError=true --run RangeMain.lean ../tests/range/events.txt > range.out
test "$(wc -l < range.out)" -eq 72
diff -u ../tests/range/expected.txt range.out
sha256sum Range.lean RangeMain.lean ../tests/range/events.txt range.out
echo RANGE-BEGIN
lake env lean -DwarningAsError=true --run RangeRules.lean
echo RANGE-END
echo RANGE-TRACE-BEGIN
cat range.out
echo RANGE-TRACE-END
