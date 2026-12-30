import Preview
open Preview
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected preview cases")
  for (line,i) in (← IO.FS.lines path).zipIdx do
    let v := {Admission.good with authorized := if i = 4 then 0 else 1}
    let (r,b) := decode line
    let code := verdict v line.utf8ByteSize r b
    let (status,reason,retry) := match code with
      | 1 => ("eligible","ok","false")
      | 2 => ("denied","capacity","true")
      | 3 => ("denied","policy","false")
      | _ => ("denied","format","false")
    let req := if code = 0 then 0 else r
    let size := if code = 0 then 0 else b
    IO.println ("{\"v\":1,\"request\":\"" ++ toString req ++ "\",\"job\":null,\"status\":\"" ++ status ++
      "\",\"reason\":\"" ++ reason ++ "\",\"retry\":" ++ retry ++ ",\"time_ms\":\"99\",\"bytes\":\"" ++ toString size ++ "\"}")
