#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Range.lean Capacity.lean CapacityMain.lean)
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
diff -u ../verification/capacity/theorems.txt found
lake build Range
test -s .lake/build/lib/lean/Range.olean
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/Capacity.olean Capacity.lean
{ echo 'import Capacity'; sed 's/^/#print axioms /' found; } > Audit.lean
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
lake env lean -DwarningAsError=true --run CapacityMain.lean ../tests/capacity/events.txt > observed
test "$(wc -l < observed)" -eq "$(wc -l < ../tests/capacity/events.txt)"
diff -u ../tests/capacity/expected.txt observed
sha256sum Range.lean Capacity.lean CapacityMain.lean ../tests/capacity/events.txt observed
awk '
  NF!=15 || $1!=($2==0) || $5+$6+$7+$8+$9+$10+$11!=4294967296 {exit 1}
  $12!=$7+$8+$9+$10+$11 || $13!=($12>$4 ? $12-$4 : 0) {exit 1}
  NR==4 && ($5!=3355443200 || $9!=268435456) {exit 1}
  NR==26 && ($13!=1073741824 || $14!=2147483648 || $15!=1) {exit 1}
  NR==40 && ($7!=1073741823 || $9!=1 || $4!=$12) {exit 1}
  {n[$2]++}
  END {if(NR!=46 || n[0]!=30 || n[1]!=4 || n[2]!=4 || n[3]!=8 || $5!=3623878656)exit 1}
' observed
printf 'import Capacity\nopen Capacity\ntheorem bad : (step initial ⟨1,1,1,3623878657⟩).reason = 0 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -E 'rfl.*failed|not definitionally equal' unsound.log
echo CAPACITY-TRACE-BEGIN
cat observed
echo CAPACITY-TRACE-END
