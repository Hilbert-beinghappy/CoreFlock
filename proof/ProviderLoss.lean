namespace ProviderLoss

-- Single-copy volatile backend. Rebuild evidence is a four-bit owner mask.
def policy (kind evidence : Nat) : Nat :=
  if kind = 1 ∧ evidence = 15 then 1 else
  if kind = 2 ∧ evidence = 16 then 2 else 0

theorem accepted (k e : Nat) : policy k e ≠ 0 ↔
    (k = 1 ∧ e = 15) ∨ (k = 2 ∧ e = 16) := by
  unfold policy
  split <;> try split
  all_goals omega

theorem protection (k e : Nat) (h : 3 ≤ k) : policy k e = 0 := by
  unfold policy
  split <;> try split
  all_goals omega

def restart (k e old fresh : Nat) :=
  if policy k e = 1 ∧ 0 < old ∧ old < fresh then fresh else 0

theorem newOnly (k e a b : Nat) (h : restart k e a b ≠ 0) :
    k = 1 ∧ e = 15 ∧ 0 < a ∧ a < b ∧ restart k e a b = b := by
  unfold restart policy at *
  repeat' split at h
  all_goals repeat' split
  all_goals omega

def report (g observed n block version : Nat) :=
  if 0 < g ∧ observed = g ∧ (n = 768 ∨ n = 3072) ∧ block < n ∧ 0 < version then
    (block*2097152,2097152,version)
  else (0,0,0)

theorem span (g o n b v : Nat) (h : (report g o n b v).2.1 ≠ 0) :
    o = g ∧ 0 < g ∧ 0 < v ∧ (report g o n b v).2.2 = v ∧
    (report g o n b v).1 + 2097152 ≤ n*2097152 ∧ n*2097152 ≤ 6442450944 := by
  unfold report at *
  split at h
  · rename_i ok
    rw [ite_eq_left ok]
    rcases ok with ⟨pos, same, size, bound, ver⟩
    refine ⟨same, pos, ver, rfl, ?_, ?_⟩
    · change b*2097152+2097152 ≤ n*2097152
      omega
    · rcases size with rfl | rfl <;> decide
  · simp at h

theorem stale (g o n b v : Nat) (h : g ≠ o) : report g o n b v = (0,0,0) := by
  simp [report, Ne.symm h]

theorem last : report 1 1 3072 3071 2 = (6440353792,2097152,2) ∧
    report 1 1 768 768 1 = (0,0,0) := by decide
end ProviderLoss

namespace ProviderLoss
def confirmed (g o n b observedBlock v observedVersion : Nat) :=
  if b = observedBlock ∧ v = observedVersion then report g o n b v else (0,0,0)

theorem identity (g o n b i v w : Nat)
    (h : (confirmed g o n b i v w).2.1 ≠ 0) : g = o ∧ b = i ∧ v = w := by
  unfold confirmed at h
  split at h
  · have a := span _ _ _ _ _ h
    omega
  · simp at h

theorem reject (g o n b i v w : Nat) (h : g ≠ o ∨ b ≠ i ∨ v ≠ w) :
    confirmed g o n b i v w = (0,0,0) := by
  unfold confirmed
  split
  · exact stale _ _ _ _ _ (by omega)
  · rfl
end ProviderLoss
