namespace Replica

def action (manifest authorized current ready version seen verified : Nat) : Nat :=
  if manifest ≠ 1 ∨ authorized ≠ 1 ∨ version = 0 then 0
  else if current = 1 then 1
  else if current = 0 ∧ ready = 1 ∧ seen = version ∧ verified = 1 then 2
  else 0

theorem deliver (m a c r v s t : Nat) :
    action m a c r v s t = 1 ↔ m = 1 ∧ a = 1 ∧ v > 0 ∧ c = 1 := by
  unfold action
  repeat' split
  all_goals omega

theorem retry (m a c r v s t : Nat) :
    action m a c r v s t = 2 ↔
    m = 1 ∧ a = 1 ∧ v > 0 ∧ c = 0 ∧ r = 1 ∧ s = v ∧ t = 1 := by
  unfold action
  repeat' split
  all_goals omega

theorem isolated (m a r v s t : Nat) : action m a 0 r v s t ≠ 1 := by
  rw [Ne,deliver]
  omega

theorem stop (m a c r v s t : Nat) (bad : m ≠ 1 ∨ a ≠ 1 ∨ v = 0) :
    action m a c r v s t = 0 := by simp [action,bad]

theorem recheck (m a r v s t fresh : Nat)
    (h : action m a 0 r v s t = 2) :
    action m a fresh 0 v 0 0 = 1 ↔ fresh = 1 := by
  rw [retry] at h
  rw [deliver]
  omega
end Replica

namespace Replica
def advance (stage checked : Nat) := if stage < 4 ∧ checked = 1 then stage+1 else 5

theorem next (s v : Nat) :
    advance s v < 5 ↔ s < 4 ∧ v = 1 := by
  unfold advance
  split <;> omega

theorem quarantine (s : Nat) : advance s 0 = 5 ∧ advance 5 s = 5 := by
  simp [advance]
end Replica
