import Std
namespace Trial

def advance (a f c : Nat) : Nat :=
  if a = 0 ∨ 7 ≤ a ∨ (a = 1 ∧ f ≠ 0) then 0
  else if a = 5 ∨ (a = 4 ∧ f = 0 ∧ c ≠ 0) then 6
  else if a = 6 ∨ f ≠ 0 ∨ c ≠ 0 then 7
  else a + 1

inductive Case where
  | done | unlock | release | work
  deriving DecidableEq

def guard (a f c : Nat) : Case → Prop
  | .done => a = 0 ∨ 7 ≤ a ∨ (a = 1 ∧ f ≠ 0)
  | .unlock => a = 5 ∨ (a = 4 ∧ f = 0 ∧ c ≠ 0)
  | .release => a = 6 ∨ (a = 1 ∧ f = 0 ∧ c ≠ 0) ∨
      (2 ≤ a ∧ a ≤ 3 ∧ (f ≠ 0 ∨ c ≠ 0)) ∨ (a = 4 ∧ f ≠ 0)
  | .work => 1 ≤ a ∧ a ≤ 4 ∧ f = 0 ∧ c = 0

def output (a : Nat) : Case → Nat
  | .done => 0
  | .unlock => 6
  | .release => 7
  | .work => a+1

def casesList := [Case.done,.unlock,.release,.work]

theorem partition (a f c : Nat) :
    ∃ k ∈ casesList, guard a f c k := by
  simp [casesList,guard]
  omega

theorem refineCase (a f c : Nat) (k : Case) : guard a f c k ↔ advance a f c = output a k ∧
    (k ≠ .work ∨ a ≤ 4) := by
  cases k <;> simp [guard,output,advance] <;> grind

theorem exactContract (a f c r : Nat) :
    (∀ k ∈ casesList, guard a f c k → r = output a k) ↔ r = advance a f c := by
  constructor
  · intro h
    obtain ⟨k,m,g⟩ := partition a f c
    exact (h k m g).trans ((refineCase a f c k).mp g).1.symm
  · rintro rfl k _ g
    exact ((refineCase a f c k).mp g).1

theorem progress (a f c : Nat) :
    advance a f c = 0 ∨ (a < advance a f c ∧ advance a f c ≤ 7) := by
  unfold advance
  grind

theorem stop (a f c : Nat) (h : f ≠ 0 ∨ c ≠ 0) :
    advance a f c = 0 ∨ advance a f c = 6 ∨ advance a f c = 7 := by
  unfold advance
  grind

theorem noReleaseOnMissing (f c : Nat) (h : f ≠ 0) : advance 1 f c = 0 := by
  simp [advance,h]

theorem noSample (a f c : Nat) (h : advance a f c = 5) :
    a = 4 ∧ f = 0 ∧ c = 0 := by
  unfold advance at h
  grind

theorem lockFailed (f c : Nat) (h : f ≠ 0) : advance 4 f c = 7 := by
  simp [advance,h]

theorem cancelLocked (c : Nat) (h : c ≠ 0) : advance 4 0 c = 6 := by
  simp [advance,h]

theorem cleanup (f c : Nat) :
    advance 5 f c = 6 ∧ advance 6 f c = 7 ∧ advance 7 f c = 0 := by
  simp [advance]

theorem invalid (a f c : Nat) (h : a = 0 ∨ 7 < a) : advance a f c = 0 := by
  unfold advance
  grind

theorem positive : [1,2,3,4,5,6,7].map (fun a => advance a 0 0) = [2,3,4,5,6,7,0] := by decide
end Trial
