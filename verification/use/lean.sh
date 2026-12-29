#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Ledger.lean Use.lean UseMain.lean UseBridge.lean UseRules.lean)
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
diff -u ../verification/use/theorems.txt found
lake build Ledger
test -s .lake/build/lib/lean/Ledger.olean
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/Use.olean Use.lean
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/UseBridge.olean UseBridge.lean
{ echo 'import UseBridge'; sed 's/^/#print axioms /' found; } > Audit.lean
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
lake env lean -DwarningAsError=true --run UseMain.lean ../tests/use/events.txt > observed
test "$(wc -l < observed)" -eq "$(wc -l < ../tests/use/events.txt)"
awk 'NF!=13 || $9+$10+$11+$12+$13!=4 {exit 1} {n[$1]++} END{if(NR!=40||n[0]!=15||n[1]!=6||n[6]!=11||n[7]!=8)exit 1}' observed
diff -u ../tests/use/expected.txt observed
sha256sum Ledger.lean Use.lean UseMain.lean ../tests/use/events.txt observed
printf 'import Use\nopen Use\ntheorem bad : verdict ⟨2,17,3,4⟩ ⟨0,31,5,20⟩ ⟨0,31,17,5,4,100,1,0⟩ = 1 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -E 'rfl.*failed|not definitionally equal' unsound.log
echo USE-TRACE-BEGIN
cat observed
echo USE-TRACE-END
echo USE-RULES-BEGIN
lake env lean -DwarningAsError=true --run UseRules.lean
echo USE-RULES-END
