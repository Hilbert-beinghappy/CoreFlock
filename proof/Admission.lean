namespace Admission
structure Request where
  actor : Nat
  session : Nat
  claimed : Nat
  now : Nat
  expiry : Nat
  policy : Nat
  revision : Nat
  approved : Nat
  image : Nat
  changes : Nat
  origin : Nat
  target : Nat
  input : Nat
  ancestors : Nat
  output : Nat
  ceiling : Nat
  used : Nat
  bytes : Nat
  live : Nat
  authorized : Nat

def valid (v : Request) : Prop :=
  (v.actor = 1 ∨ v.actor = 2) ∧ v.session ≠ 0 ∧ v.claimed = v.session ∧
  v.now < v.expiry ∧ v.policy ≠ 0 ∧ v.revision = v.policy ∧ v.approved ≠ 0 ∧
  v.image = v.approved ∧ v.changes = 0 ∧ v.origin ≠ 0 ∧ v.target ≠ 0 ∧
  v.input ≤ 1 ∧ v.ancestors ≤ 1 ∧ v.output ≤ 1 ∧
  (v.origin = v.target ∨ (v.input = 1 ∧ v.ancestors = 1)) ∧
  v.output ≤ v.input ∧ v.output ≤ v.ancestors ∧ v.bytes > 0 ∧
  v.used + v.bytes ≤ v.ceiling ∧ v.live = 1 ∧ v.authorized = 1

instance (v : Request) : Decidable (valid v) := by unfold valid; infer_instance
def check (v : Request) : Nat := if valid v then 1 else 0
theorem allow (v : Request) : check v = 1 ↔ valid v := by simp [check]
theorem denied (v : Request) : check v = 0 ↔ ¬valid v := by simp [check]
theorem budget (v : Request) (h : check v = 1) :
    v.used < v.ceiling ∧ 0 < v.bytes ∧ v.bytes ≤ v.ceiling - v.used := by
  rw [allow] at h
  unfold valid at h
  omega
theorem exact (u b c : Nat) : u + b ≤ c ↔ u ≤ c ∧ b ≤ c-u := by omega
theorem closed (v : Request) (h : check v = 1) :
    v.changes = 0 ∧ v.image = v.approved ∧ v.authorized = 1 ∧ v.live = 1 := by
  rw [allow] at h
  unfold valid at h
  omega
theorem expired (v : Request) (h : v.expiry ≤ v.now) : check v = 0 := by
  rw [denied]
  unfold valid
  omega
theorem inherited (v : Request) (h : check v = 1) (r : v.origin ≠ v.target ∨ v.output = 1) :
    v.input = 1 ∧ v.ancestors = 1 := by
  rw [allow] at h
  unfold valid at h
  omega
def good : Request := ⟨1,2,2,99,100,3,3,4,4,0,5,6,1,1,0,4294967296,1,4294967295,1,1⟩
theorem boundary : check good = 1 ∧ check {good with bytes := 4294967296} = 0 := by decide
end Admission
