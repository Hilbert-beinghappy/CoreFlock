#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Ledger.lean Bytes.lean Use.lean Lifetime.lean LifetimeMain.lean)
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
diff -u ../verification/lifetime/theorems.txt found
lake build Ledger
test -s .lake/build/lib/lean/Ledger.olean
for mod in Bytes Use; do
    lake env lean -DwarningAsError=true -o ".lake/build/lib/lean/$mod.olean" "$mod.lean"
done
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/Lifetime.olean Lifetime.lean
{ echo 'import Lifetime'; sed 's/^/#print axioms /' found; } > Audit.lean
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
lake env lean -DwarningAsError=true --run LifetimeMain.lean ../tests/lifetime/events.txt > observed
test "$(wc -l < observed)" -eq "$(wc -l < ../tests/lifetime/events.txt)"
diff -u ../tests/lifetime/expected.txt observed
sha256sum Ledger.lean Bytes.lean Use.lean Lifetime.lean LifetimeMain.lean ../tests/lifetime/events.txt observed
awk '
  NF!=25 || $21+$22+$23+$24+$25!=8 {exit 1}
  NR==20 && ($1!=6 || $3!=5 || $23!=4 || $24!=4) {exit 1}
  NR==40 && ($1!=7 || $3!=6 || $25!=4) {exit 1}
  NR==47 && ($1!=1 || $2!=77) {exit 1}
  NR==50 && ($1!=6 || $12!=4 || $24!=4) {exit 1}
  END {if(NR!=53 || $21!=8)exit 1}
' observed
printf 'import Lifetime\nopen Use\ntheorem bad : verdict ⟨2,1,2,4⟩ ⟨1,3,1,50⟩ ⟨1,3,1,1,4,50,1,1⟩ = 1 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -E 'rfl.*failed|not definitionally equal' unsound.log
echo LIFETIME-TRACE-BEGIN
cat observed
echo LIFETIME-TRACE-END
