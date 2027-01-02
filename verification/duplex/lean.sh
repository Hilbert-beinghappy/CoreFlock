#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd proof
test ! -e .lake
lean --version | grep -F 'version 4.37.1,'
lake --version
sources=(Window.lean Visit.lean Progress.lean Touch.lean Mapping.lean Decision.lean Authority.lean Lane.lean Hello.lean Octets.lean Pair.lean Session.lean RecordInput.lean Duplex.lean DuplexMain.lean Service.lean Resident.lean Pace.lean Chunk.lean Receipt.lean Replica.lean ObjectTrial.lean Live.lean LiveMain.lean PageTraceMain.lean)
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
diff -u ../verification/duplex/theorems.txt found
mkdir -p .lake/build/lib/lean
for mod in Window Visit Progress Touch Mapping Decision Authority Lane Hello Octets Pair Session RecordInput Duplex Service Resident Pace Chunk Receipt Replica ObjectTrial Live; do
    lake env lean -DwarningAsError=true -o ".lake/build/lib/lean/$mod.olean" "$mod.lean"
done
{ echo 'import Live'; sed 's/^/#print axioms /' found; } > Audit.lean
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
printf 'import Live\nopen Live\ntheorem bad : bind true false true = 2 := by rfl\n' > Unsound.lean
if lake env lean -DwarningAsError=true Unsound.lean > unsound.log 2>&1; then exit 1; fi
grep -Eq '^Unsound.lean:3:[0-9]+: error: Tactic .rfl. failed' unsound.log
test "$(grep -c 'error:' unsound.log)" = 1
echo 'REJECTED absent round trip counterexample'
echo "AUDITED $(wc -l < found) declarations"
sha256sum Duplex.lean
lake env lean -DwarningAsError=true --run DuplexMain.lean > trace
diff -u ../tests/duplex/expected.txt trace
test "$(wc -l < trace)" = 404
sha256sum DuplexMain.lean trace
lake env lean -DwarningAsError=true --run LiveMain.lean > live
diff -u ../tests/duplex/live.txt live
test "$(wc -l < live)" = 305
sha256sum Live.lean LiveMain.lean live
lake env lean -DwarningAsError=true --run PageTraceMain.lean > page-requests
test "$(wc -l < page-requests)" = 10240
sha256sum PageTraceMain.lean page-requests
