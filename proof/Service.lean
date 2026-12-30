namespace Service

structure Input where
  phase : Nat
  event : Nat
  ref : Nat
  observed : Nat
  control : Nat
  data : Nat
  live : Nat
  evidence : Nat

def step (v : Input) : Nat :=
  if v.phase ≥ 1 ∧ v.phase ≤ 5 ∧ v.event = v.phase ∧ v.ref ≠ 0 ∧
     v.observed = v.ref ∧ v.control = 1 ∧ v.data = 1 ∧ v.live = 1 ∧ v.evidence = 1
  then if v.phase = 5 then 2 else v.phase + 1
  else 0

theorem safe (v : Input) (h : step v ≠ 0) :
    v.event = v.phase ∧ v.ref ≠ 0 ∧ v.observed = v.ref ∧ v.control = 1 ∧
    v.data = 1 ∧ v.live = 1 ∧ v.evidence = 1 ∧ 2 ≤ step v ∧ step v ≤ 5 := by
  unfold step at *
  split at h
  · rename_i ok
    rw [ite_eq_left ok]
    split <;> omega
  · contradiction

theorem stopped (v : Input) (h : v.phase = 0) : step v = 0 := by
  simp [step, h]

theorem order (v : Input) (h : step v ≠ 0) :
    (v.phase = 1 ∧ step v = 2) ∨ (v.phase = 2 ∧ step v = 3) ∨
    (v.phase = 3 ∧ step v = 4) ∨ (v.phase = 4 ∧ step v = 5) ∨
    (v.phase = 5 ∧ step v = 2) := by
  unfold step at *
  split at h
  · rename_i ok
    rw [ite_eq_left ok]
    split <;> omega
  · contradiction

def good (p : Nat) : Input := ⟨p,p,1,1,1,1,1,1⟩
theorem cycle : [1,2,3,4,5,2].map (fun n => step (good n)) = [2,3,4,5,2,3] := by rfl
theorem revoked (v : Input) (h : v.live ≠ 1) : step v = 0 := by simp [step,h]
theorem disconnected (v : Input) (h : v.data ≠ 1) : step v = 0 := by simp [step,h]
theorem stale (v : Input) (h : v.observed ≠ v.ref) : step v = 0 := by simp [step,h]
end Service
