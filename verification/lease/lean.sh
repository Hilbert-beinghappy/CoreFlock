#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Ledger.lean Lease.lean LeaseMain.lean LeaseBridge.lean LeaseRules.lean)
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
diff -u ../verification/lease/theorems.txt found
lake build Ledger
test -s .lake/build/lib/lean/Ledger.olean
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/Lease.olean Lease.lean
lake env lean -DwarningAsError=true -o .lake/build/lib/lean/LeaseBridge.olean LeaseBridge.lean
{ echo 'import LeaseBridge'; sed 's/^/#print axioms /' found; } > Audit.lean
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
lake env lean -DwarningAsError=true --run LeaseMain.lean ../tests/lease/events.txt > observed
test "$(wc -l < observed)" -eq "$(wc -l < ../tests/lease/events.txt)"
awk 'NF!=14 || $10+$11+$12+$13+$14!=4 {exit 1} $1==1{a++} $1==0{r++} END{if(!a||!r)exit 1}' observed
diff -u ../tests/lease/expected.txt observed
sha256sum Ledger.lean Lease.lean LeaseMain.lean ../tests/lease/events.txt observed
printf 'import Lease\nopen Lease\ntheorem bad : (issue ⟨3,1,⟨3,1,1,4⟩⟩ 4).mode = 5 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -E 'rfl.*failed|not definitionally equal' unsound.log
echo LEASE-TRACE-BEGIN
cat observed
echo LEASE-TRACE-END
for section in rules table phase; do
  args=()
  if [[ $section != rules ]]; then args+=("--$section"); fi
  echo "LEASE-$section-BEGIN"
  lake env lean -DwarningAsError=true --run LeaseRules.lean "${args[@]}"
  echo "LEASE-$section-END"
done
