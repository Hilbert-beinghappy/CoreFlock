import Preview
namespace Job
structure Slot where
  owner : Nat
  id : Nat
  phase : Nat

def empty : Slot := ⟨0,0,0⟩
def decideJob (s : Slot) (v : Admission.Request) (p r op : Nat) : Nat :=
  if p = 0 ∨ r = 0 ∨ (op ≠ 1 ∧ op ≠ 2) then 0
  else if Admission.check {v with used := 0, ceiling := 4096, bytes := 4096} ≠ 1 then 0
  else if s.phase = 0 then
    if s.owner = 0 ∧ s.id = 0 ∧ op = 1 ∧ Admission.check {v with bytes := 4096} = 1 then 1 else 0
  else if s.owner = p ∧ s.id = r ∧ s.phase ≤ 3 then 2 else 0

theorem start (s : Slot) (v : Admission.Request) (p r op : Nat)
    (h : decideJob s v p r op = 1) :
    s.phase = 0 ∧ s.owner = 0 ∧ s.id = 0 ∧ p ≠ 0 ∧ r ≠ 0 ∧ op = 1 ∧
    Admission.valid {v with bytes := 4096} := by
  rw [← Admission.allow]
  unfold decideJob at h
  split at h
  · contradiction
  · split at h
    · contradiction
    · split at h
      · split at h <;> simp_all
      · split at h <;> contradiction

theorem readOwn (s : Slot) (v : Admission.Request) (p r op : Nat)
    (h : decideJob s v p r op = 2) :
    s.owner = p ∧ s.id = r ∧ s.phase ≠ 0 ∧ s.phase ≤ 3 ∧
    Admission.valid {v with used := 0, ceiling := 4096, bytes := 4096} := by
  rw [← Admission.allow]
  unfold decideJob at h
  split at h
  · contradiction
  · split at h
    · contradiction
    · split at h
      · split at h <;> contradiction
      · split at h <;> simp_all

theorem once (s : Slot) (v : Admission.Request) (p r op : Nat) (h : s.phase ≠ 0) :
    decideJob s v p r op ≠ 1 := fun ok => h (start s v p r op ok).1

theorem query (s : Slot) (v : Admission.Request) (p r : Nat) :
    decideJob s v p r 2 ≠ 1 := by
  intro h
  have a := start s v p r 2 h
  omega

def finish (touched marker released : Nat) : Nat :=
  if touched = 1 ∧ marker = 165 ∧ released = 1 then 2 else 3
theorem success (t m u : Nat) : finish t m u = 2 ↔ t = 1 ∧ m = 165 ∧ u = 1 := by
  simp [finish]

theorem reconnect : decideJob ⟨8,7,2⟩ {Admission.good with session := 3, claimed := 3, ceiling := 0} 8 7 2 = 2 := by decide
end Job

namespace Job
def disconnect (s : Slot) : Slot := s

theorem retained (p r : Nat) (v : Admission.Request) (hp : p ≠ 0) (hr : r ≠ 0)
    (valid : Admission.valid {v with used := 0, ceiling := 4096, bytes := 4096}) :
    decideJob (disconnect ⟨p,r,2⟩) v p r 2 = 2 ∧
    decideJob (disconnect ⟨p,r,2⟩) v p r 1 = 2 := by
  have ok := (Admission.allow _).mpr valid
  simp [disconnect,decideJob,hp,hr,ok]

theorem isolated (p r q : Nat) (v : Admission.Request) (h : p ≠ q) :
    decideJob (disconnect ⟨p,r,2⟩) v q r 2 = 0 := by
  simp [disconnect,decideJob,h]
end Job
