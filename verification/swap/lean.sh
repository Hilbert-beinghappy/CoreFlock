#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Swap.lean SwapMain.lean)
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
diff -u ../verification/swap/theorems.txt found
mkdir -p .lake/build/lib/lean
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/Swap.olean Swap.lean
{ echo 'import Swap'; sed 's/^/#print axioms /' found; } > Audit.lean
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
lake env lean -DwarningAsError=true --run SwapMain.lean ../tests/swap/events.txt trace > observed
test "$(wc -l < observed)" -eq "$(wc -l < ../tests/swap/events.txt)"
diff -u ../tests/swap/expected.txt observed
awk 'NF!=32{exit 1} {seen[$4]=1; n[$1]++} END{if(NR!=88||length(seen)!=21||n[0]!=22||n[1]!=60||n[2]!=6)exit 1}' observed
lake env lean -DwarningAsError=true --run SwapMain.lean ../tests/swap/events.txt probe > matrix
awk 'NF!=32{exit 1} END{if(NR!=5984)exit 1}' matrix
sha256sum matrix
sha256sum Swap.lean SwapMain.lean ../tests/swap/events.txt observed
printf 'import Swap\nopen Swap\ntheorem bad : advance 6 12 = some 16 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -E 'rfl.*failed|not definitionally equal' unsound.log
echo SWAP-TRACE-BEGIN
cat observed
echo SWAP-TRACE-END
