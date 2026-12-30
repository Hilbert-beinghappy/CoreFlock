#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Range.lean Fragment.lean FragmentMain.lean)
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
diff -u ../verification/fragment/theorems.txt found
lake build Range
test -s .lake/build/lib/lean/Range.olean
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/Fragment.olean Fragment.lean
{ echo 'import Fragment'; sed 's/^/#print axioms /' found; } > Audit.lean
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
lake env lean -DwarningAsError=true --run FragmentMain.lean ../tests/fragment/events.txt > observed
test "$(wc -l < observed)" -eq "$(wc -l < ../tests/fragment/events.txt)"
diff -u ../tests/fragment/expected.txt observed
sha256sum Range.lean Fragment.lean FragmentMain.lean ../tests/fragment/events.txt observed
awk 'NF!=10 || $1!=($2==0) {exit 1} {n[$2]++} END{if(NR!=39||n[0]!=32||n[1]!=2||n[2]!=4||n[3]!=1)exit 1}' observed
printf 'import Fragment\nopen Fragment\ntheorem bad : (contiguous full 170 2 1).reason = 0 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -E 'rfl.*failed|not definitionally equal' unsound.log
echo FRAGMENT-TRACE-BEGIN
cat observed
echo FRAGMENT-TRACE-END
