#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Visit.lean Progress.lean ProgressMain.lean)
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
diff -u ../verification/progress/theorems.txt found
mkdir -p .lake/build/lib/lean
for mod in Visit Progress; do
    lake env lean -DwarningAsError=true -o ".lake/build/lib/lean/$mod.olean" "$mod.lean"
done
{ echo 'import Progress'; sed 's/^/#print axioms /' found; } > Audit.lean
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
printf 'import Progress\nopen Progress\ntheorem bad : step 384 9 0 (expected 384 9 0) = 1 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -Eq '^Unsound.lean:3:[0-9]+: error: Tactic .rfl. failed' unsound.log
test "$(grep -c 'error:' unsound.log)" = 1
echo 'REJECTED stopped cursor counterexample'
echo "AUDITED $(wc -l < found) declarations"
lake env lean -DwarningAsError=true --run ProgressMain.lean ../tests/progress/events.txt > observed
sed -n '/^ACSL-BEGIN$/,/^ACSL-END$/p' observed
sed '1,/^ACSL-END$/d' observed > trace
diff -u ../tests/progress/expected.txt trace
test "$(wc -l < trace)" = 27
sha256sum ProgressMain.lean trace
