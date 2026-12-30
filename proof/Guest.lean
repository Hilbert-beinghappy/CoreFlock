import Preflight
import Trial
import Touch
import Mapping

namespace Guest

def order (fail cancel : Nat) : Nat → Nat → List Nat
  | 0, _ => []
  | fuel+1, a =>
    if a = 0 then [] else a :: order fail cancel fuel
      (Trial.advance a (if fail = a then 1 else 0) (if cancel = a then 1 else 0))

def path (f c : Nat) := (order f c 7 1).foldl (fun n a => 10*n+a) 0

theorem success : path 0 0 = 1234567 := by decide
theorem cancel : path 0 4 = 123467 := by decide
theorem lock : path 4 0 = 12347 := by decide
theorem observe : path 5 0 = 1234567 := by decide
theorem earlier : path 1 0 = 1 ∧ path 2 0 = 127 ∧ path 3 0 = 1237 := by decide
theorem later : path 6 0 = 1234567 ∧ path 7 0 = 1234567 := by decide
theorem cap : 200704*4096 = Preflight.pinned ∧ Preflight.pinned + 112*1048576 +
    Preflight.reserve = Preflight.cap := by decide
theorem marker : Touch.allowed 4096 165 ∧ Touch.allowed 200704 90 := by decide
theorem policy : Preflight.localOK {process := 50331649} = false ∧
    Preflight.localOK {swap := 1} = false := ⟨Preflight.helperOver, Preflight.swapOn⟩
theorem short (s : Mapping.Sample) (h : s .locked + 4096 = s .need) :
    Mapping.verdict s = 0 := by
  by_cases a : Mapping.verdict s = 0
  · exact a
  · have := Mapping.bytes s a
    omega
theorem split (s : Mapping.Sample) (h : s .count ≠ 1) : Mapping.verdict s = 0 := by
  by_cases a : Mapping.verdict s = 0
  · exact a
  · have := Mapping.matching s a
    omega
theorem backed (s : Mapping.Sample) (h : s .file > 0) : Mapping.verdict s = 0 := by
  by_cases a : Mapping.verdict s = 0
  · exact a
  · have := Mapping.bytes s a
    omega
theorem kinds : Mapping.verdict (Mapping.sample 0 16777216) = 1 ∧
    Mapping.verdict (Mapping.sample 1 Preflight.pinned) = 2 :=
  ⟨Mapping.diagnostic, Mapping.production⟩
end Guest

namespace Single
def fits (stable scratch need : Nat) : Bool :=
  decide (stable = 805306368 ∧ scratch = 16777216 ∧ 0 < need ∧ need ≤ stable)
theorem bounded (s t b : Nat) (h : fits s t b = true) :
    b + t ≤ 822083584 ∧ b ≤ 805306368 := by
  simp [fits] at h
  omega
theorem neverFull (s t : Nat) : fits s t 1610612736 = false := by
  simp [fits]
  omega
theorem small : fits 805306368 16777216 16777216 = true := by decide
theorem noScratch : fits 805306368 16777216 805306369 = false := by decide
end Single

namespace Single
def marker (i : Nat) := i % 256
theorem inversion (i : Nat) : marker i ≤ 255 ∧ 255 - marker i ≤ 255 ∧
    255 - (255 - marker i) = marker i ∧ marker i ≠ 255 - marker i := by
  unfold marker
  omega
theorem index (i : Nat) (h : i < 16777216) : i+1 ≤ 16777216 := by omega
end Single
