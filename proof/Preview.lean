import Decimal
import Admission
namespace Preview

def accept (n req bytes : Nat) : Prop :=
  n ≤ 128 ∧ 0 < req ∧ req ≤ Decimal.limit ∧ 0 < bytes ∧ bytes ≤ Decimal.limit
instance (n r b : Nat) : Decidable (accept n r b) := by unfold accept; infer_instance

def verdict (v : Admission.Request) (n req bytes : Nat) : Nat :=
  if accept n req bytes then
    if Admission.check {v with bytes := bytes} = 1 then 1
    else if Admission.check {v with bytes := 1, used := 0, ceiling := 1} = 1 then 2 else 3
  else 0

theorem eligible (v : Admission.Request) (n r b : Nat) :
    verdict v n r b = 1 ↔ accept n r b ∧ Admission.valid {v with bytes := b} := by
  unfold verdict
  rw [← Admission.allow]
  by_cases frame : accept n r b
  · rw [ite_eq_left frame, and_iff_right frame]
    split
    · simp_all
    · split <;> simp_all
  · simp [frame]

theorem oversized (v : Admission.Request) (n r b : Nat) (h : 128 < n) :
    verdict v n r b = 0 := by simp [verdict,accept, Nat.not_le.mpr h]

theorem hidden (v : Admission.Request) (n r b : Nat) (h : v.authorized = 0) :
    verdict v n r b ≠ 1 ∧ verdict v n r b ≠ 2 := by
  simp [verdict,Admission.check,Admission.valid,h]
  split <;> decide

theorem bound (v : Admission.Request) (n r b : Nat) (ok : verdict v n r b = 1) :
    0 < r ∧ r ≤ Decimal.limit ∧ 0 < b ∧ v.used + b ≤ v.ceiling := by
  have h := (eligible v n r b).mp ok
  simp only [accept,Admission.valid] at h
  omega

def number (s : String) : Nat :=
  let d := Decimal.read 0 0 (s.toList.map Char.toNat)
  if d.2 = 1 then d.1 else 0

def decode (s : String) : Nat × Nat :=
  match s.splitOn "\"" with
  | ["{","v",":1,","op",":","preview",",","request",":",r,",","bytes",":",b,"}"] =>
    (number r, number b)
  | _ => (0,0)

theorem precision : number "9007199254740993" = 9007199254740993 := by decide
end Preview
