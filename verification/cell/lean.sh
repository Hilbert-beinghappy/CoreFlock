#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Ledger.lean Bridge.lean Bytes.lean BytesMain.lean BytesBridge.lean CellBridge.lean CellRules.lean)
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
diff -u ../verification/cell/theorems.txt found
lake build Bridge
test -s .lake/build/lib/lean/Ledger.olean
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/Bytes.olean Bytes.lean
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/BytesBridge.olean BytesBridge.lean
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/CellBridge.olean CellBridge.lean
{ echo 'import CellBridge'; sed 's/^/#print axioms /' found; } > Audit.lean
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
lake env lean -DwarningAsError=true --run BytesMain.lean ../tests/bytes/events.txt > observed
test "$(wc -l < observed)" -eq "$(wc -l < ../tests/bytes/events.txt)"
awk 'NF!=20 {exit 1} $1==1{a++} $1==0{r++} END{if(a!=69||r!=56)exit 1}' observed
diff -u ../tests/bytes/expected.txt observed
sha256sum Ledger.lean Bytes.lean BytesMain.lean ../tests/bytes/events.txt observed
printf 'import CellBridge\nopen Bytes\ntheorem bad : (advance ⟨⟨4,1,1,4⟩,zero,false⟩ ⟨8,1,1,0,0⟩).ok = 1 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -E 'rfl.*failed|not definitionally equal' unsound.log
echo CELL-TRACE-BEGIN
cat observed
echo CELL-TRACE-END
echo CELL-RULES-BEGIN
lake env lean -DwarningAsError=true --run CellRules.lean
echo CELL-RULES-END
