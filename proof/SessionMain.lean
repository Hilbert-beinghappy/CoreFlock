import Session
open Session

def main : IO Unit := do
  let here : Authority := ⟨Pair.witness.key,7⟩
  let c := send peer 2 1
  let d := send peer 2 2
  let test := authorize Pair.witness 7 2 c
  for ok in [receive peer 1 1 (send here 1 1),receive peer 1 2 (send here 1 2),
      test d,test c,check 1,test {d with binding := 5},test {d with policy := 6},
      test {d with receiverBoot := 3},test {d with job := 10},test {d with attempt := 2},
      authorize {Pair.witness with stop := 1} 7 2 c d,
      authorize {Pair.witness with tick := 7200000} 7 2 c d] do
    IO.println (if ok then 1 else 0)
  for m in [send here 1 1,send here 1 2,c,d] do
    let bytes := (wire m).flatMap fun b => [b.a,b.b,b.c,b.d]
    IO.println (String.intercalate " " (bytes.map toString))
