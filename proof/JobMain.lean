import Job
open Job
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected job cases")
  let mut s := empty
  for (line,i) in (← IO.FS.lines path).zipIdx do
    let (op,r) := match line.splitOn "\"" with
      | ["{","v",":1,","op",":",kind,",","request",":",id,"}"] =>
        (if kind = "submit" then 1 else if kind = "status" then 2 else 0, Preview.number id)
      | _ => (0,0)
    let p := if i = 4 then 9 else 8
    let v := {Admission.good with
      session := i+1, claimed := i+1,
      actor := if i = 11 then 2 else 1, expiry := if i = 5 then 99 else 100,
      authorized := if i = 6 then 0 else 1, ceiling := if i = 3 then 0 else 4097}
    let code := decideJob s v p r op
    let (job,status,reason,size) := match code with
      | 1 => ("\"" ++ toString r ++ "\"","accepted","ok",4096)
      | 2 => ("\"" ++ toString r ++ "\"","completed","ok",4096)
      | _ => ("null","denied","rejected",0)
    IO.println ("{\"v\":1,\"request\":\"" ++ toString r ++ "\",\"job\":" ++ job ++
      ",\"status\":\"" ++ status ++ "\",\"reason\":\"" ++ reason ++
      "\",\"retry\":false,\"time_ms\":\"99\",\"bytes\":\"" ++ toString size ++ "\"}")
    if code = 1 then s := ⟨p,r,finish 1 165 1⟩
