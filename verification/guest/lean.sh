#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Visit.lean Progress.lean Preflight.lean Trial.lean Touch.lean Mapping.lean Guest.lean GuestMain.lean)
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
diff -u ../verification/guest/theorems.txt found
mkdir -p .lake/build/lib/lean
for mod in Visit Progress Preflight Trial Touch Mapping Guest; do
    lake env lean -DwarningAsError=true -o ".lake/build/lib/lean/$mod.olean" "$mod.lean"
done
{ echo 'import Guest'; sed 's/^/#print axioms /' found; } > Audit.lean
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
printf 'import Guest\nopen Guest\ntheorem bad : path 4 0 = 1234567 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -Eq '^Unsound.lean:3:[0-9]+: error: Tactic .rfl. failed' unsound.log
test "$(grep -c 'error:' unsound.log)" = 1
echo 'REJECTED sampling after lock failure counterexample'
echo "AUDITED $(wc -l < found) declarations"
sha256sum Guest.lean
lake env lean -DwarningAsError=true --run GuestMain.lean > trace
diff -u ../tests/guest/expected.txt trace
test "$(wc -l < trace)" = 17
sha256sum GuestMain.lean trace
