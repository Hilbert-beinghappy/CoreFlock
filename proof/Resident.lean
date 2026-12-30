import Service
namespace Resident

def consume (p ticket observed event evidence : Nat) (guarded : Bool) : Nat :=
  Service.step ⟨p,event,ticket,observed,1,1,if guarded then 1 else 0,evidence⟩

theorem authorized (p t o e a : Nat) (g : Bool) (h : consume p t o e a g ≠ 0) :
    g = true ∧ t ≠ 0 ∧ o = t ∧ e = p ∧ a = 1 := by
  unfold consume at h
  have s := Service.safe _ h
  simp only at s
  cases g <;> simp_all

theorem singleUse (p t e a : Nat) (g : Bool) : consume p (t+1) t e a g = 0 := by
  apply Service.stale
  simp

theorem withdrawn (p t o e a : Nat) : consume p t o e a false = 0 := by
  apply Service.revoked
  simp

theorem boundedTicket (t : Nat) (h : t < 4294967295) :
    t < t+1 ∧ t+1 ≤ 4294967295 := by omega

def trace (p t : Nat) : List Nat → List Nat
  | [] => []
  | e :: es =>
    let n := consume p t t e 1 true
    if n = 0 then [] else n :: (if t < 4294967295 then trace n (t+1) es else [])

theorem twice : trace 1 1 [1,2,3,4,5,2,3,4,5] = [2,3,4,5,2,3,4,5,2] := by decide
theorem noRestart : trace 1 1 [1,2,4,3,4,5] = [2,3] := by decide
theorem last : trace 1 4294967295 [1,2] = [2] := by decide
end Resident
