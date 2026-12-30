#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Ledger.lean Bytes.lean Views.lean ViewsMain.lean)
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
diff -u ../verification/views/theorems.txt found
lake build Ledger
test -s .lake/build/lib/lean/Ledger.olean
for mod in Bytes; do
    lake env lean -DwarningAsError=true -o ".lake/build/lib/lean/$mod.olean" "$mod.lean"
done
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/Views.olean Views.lean
{ echo 'import Views'; sed 's/^/#print axioms /' found; } > Audit.lean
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
lake env lean -DwarningAsError=true --run ViewsMain.lean ../tests/views/events.txt > observed
test "$(wc -l < observed)" -eq "$(wc -l < ../tests/views/events.txt)"
diff -u ../tests/views/expected.txt observed
sha256sum Ledger.lean Bytes.lean Views.lean ViewsMain.lean ../tests/views/events.txt observed
awk 'NF!=44 || $8+$9+$10!=12 || $12+$13+$14!=12 {exit 1} {seen[$1]=1} END{if(NR!=56||length(seen)!=9)exit 1}' observed
printf 'import Views\nopen Views\ntheorem bad : width 7 3 = 3 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -E 'rfl.*failed|not definitionally equal' unsound.log
echo VIEWS-TRACE-BEGIN
cat observed
echo VIEWS-TRACE-END
