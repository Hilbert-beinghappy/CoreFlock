#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
if grep -Enw 'sorry|admit|sorryAx|axiom|unsafe|native_decide|implemented_by|extern|run_tac|run_cmd|trustCompiler|set_option|partial|opaque' Ledger.lean Bridge.lean Main.lean; then
  echo 'Unexpected trust boundary' >&2
  exit 1
else
  test "$?" = 1 || exit 1
fi
sed -nE 's/^[[:space:]]*theorem ([[:alnum:]_]+).*/\1/p' Ledger.lean Bridge.lean > found
test -s found
test "$(sort -u found | wc -l)" -eq "$(wc -l < found)"
test "$(grep -Ewc 'theorem|lemma' Ledger.lean Bridge.lean Main.lean -h | awk '{n+=$1}END{print n}')" -eq "$(wc -l < found)"
diff -u ../verification/theorems.txt found
lake build
test -s .lake/build/lib/lean/Ledger.olean
{ echo 'import Bridge'; sed 's/^/#print axioms Ledger./' found; } > Audit.lean
lake env lean -DwarningAsError=true Audit.lean > audit.log
cat audit.log
awk '
  NR==FNR {need["\047Ledger." $0 "\047"]=1; next}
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
sha256sum Ledger.lean Bridge.lean Main.lean ../tests/ledger/events.txt observed
