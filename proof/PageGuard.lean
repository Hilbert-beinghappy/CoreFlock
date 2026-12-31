import Admission
namespace PageGuard
open Admission

def width (v : Request) : Nat :=
  if v.origin ≠ v.target ∧ v.bytes = 4096 ∧ check v = 1 then 4096 else 0

theorem exact (v : Request) :
    width v = 4096 ↔ v.origin ≠ v.target ∧ v.bytes = 4096 ∧ valid v := by
  simp [width, allow]

theorem restricted (v : Request) (h : v.input ≠ 1 ∨ v.ancestors ≠ 1) :
    width v = 0 := by
  unfold width
  split
  · rename_i p
    have a := inherited v p.2.2 (.inl p.1)
    omega
  · rfl

def emit (v : Request) (readPage : Unit → List Nat) : List Nat :=
  if width v = 4096 then readPage () else []

theorem silent (v : Request) (readPage : Unit → List Nat)
    (h : v.input ≠ 1 ∨ v.ancestors ≠ 1) : emit v readPage = [] := by
  simp [emit,restricted v h]

theorem noLeak (v : Request) (a b : Unit → List Nat)
    (h : v.input ≠ 1 ∨ v.ancestors ≠ 1) : emit v a = emit v b := by
  rw [silent v a h,silent v b h]

theorem controls :
    width {good with bytes := 4096} = 4096 ∧
    width {good with bytes := 4096, input := 0} = 0 ∧
    width {good with bytes := 4096, ancestors := 0} = 0 := by decide
end PageGuard
