import Session
namespace RecordInput

open Session

def accepts (a : Authority) (kind lane count : Nat) (clean : Bool) (m : Hello.Record) :=
  clean && count == 48 && receive a kind lane m

theorem complete (a : Authority) (k l n : Nat) (ok : Bool) (m : Hello.Record) :
    accepts a k l n ok m = true ↔
      ok = true ∧ n = 48 ∧ Hello.valid (expect a k l) ∧ m = send (flip a) k l := by
  simp [accepts,receive,Hello.exact,orientation,and_assoc]

theorem truncated (a : Authority) (k l n : Nat) (ok : Bool) (m : Hello.Record)
    (h : n < 48) : accepts a k l n ok m = false := by
  simp [accepts,show n ≠ 48 by omega]

theorem trailing (a : Authority) (k l n : Nat) (ok : Bool) (m : Hello.Record)
    (h : 48 < n) : accepts a k l n ok m = false := by
  simp [accepts,show n ≠ 48 by omega]

theorem readFailure (a : Authority) (k l n : Nat) (m : Hello.Record) :
    accepts a k l n false m = false := by simp [accepts]

theorem exactSender (a b : Authority) (k l n p r : Nat) (ok : Bool)
    (h : accepts a k l n ok (send b p r)) :
    b = flip a ∧ p = k ∧ r = l := by
  simp only [accepts,Bool.and_eq_true] at h
  exact agreement _ _ _ _ _ _ h.2

def localA (g : Nat) : Authority := ⟨⟨1,2,11,3,4,5,g⟩,7⟩
def localB (g : Nat) := flip (localA g)

def pairCheck (g : Nat) (c d : Hello.Record) :=
  accepts (localB g) 1 1 48 true c && accepts (localB g) 1 2 48 true d

theorem replyRequiresBoth (g : Nat) (c d : Hello.Record) (h : pairCheck g c d) :
    c = send (localA g) 1 1 ∧ d = send (localA g) 1 2 := by
  simp only [pairCheck,Bool.and_eq_true] at h
  exact ⟨((complete _ _ _ _ _ _).mp h.1).2.2.2,((complete _ _ _ _ _ _).mp h.2).2.2.2⟩

theorem live : pairCheck 6 (send (localA 6) 1 1) (send (localA 6) 1 2) = true := by decide
theorem stale : pairCheck 6 (send (localA 6) 1 1) (send (localA 5) 1 2) = false := by decide
end RecordInput
