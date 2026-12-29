import Range

namespace Fragment

abbrev full : Nat := 8388608
abbrev small : Nat := 4

structure Command where
  op : Nat
  x : Nat
  y : Nat
  deriving DecidableEq, Repr

structure Change where
  reason : Nat
  mask : Nat
  first : Nat
  second : Nat
  deriving DecidableEq, Repr

def occupied (m i : Nat) : Bool := m / (2 ^ i) % 2 == 1

def prepend (s : Range.Span) : List Range.Span → List Range.Span
  | [] => [s]
  | t :: ts =>
    match Range.merge s t with
    | some u => u :: ts
    | none => s :: t :: ts

/-- Enumerate free segments right to left, merging only touching intervals. -/
def runs (w m : Nat) : List Range.Span :=
  (List.range 8).foldr (fun i rest =>
    if occupied m i then rest else prepend ⟨i * w, (i + 1) * w⟩ rest) []

def freeBytes (w m : Nat) := ((runs w m).map Range.bytes).sum

def largest (w m : Nat) :=
  (runs w m).foldl (fun acc s => max acc (Range.bytes s)) 0

def percentage (f c : Nat) := if f = 0 then 101 else 100 * (f - c) / f

def firstFit (n a : Nat) : List Range.Span → Option Range.Span
  | [] => none
  | s :: rest =>
    match Range.carve s n a with
    | some p => some p.body
    | none => firstFit n a rest

def start (w m x y : Nat) : Option Nat :=
  (firstFit (x * w) (y * w) (runs w m)).map (fun s => s.lo / w)

def reject (w m x : Nat) : Change :=
  ⟨if freeBytes w m < x * w then 1 else 2, m, 8, 8⟩

def contiguous (w m x y : Nat) : Change :=
  match start w m x y with
  | none => reject w m x
  | some i => ⟨0, m + (2 ^ x - 1) * 2 ^ i, i, 8⟩

def pair (w m : Nat) : Change :=
  match start w m 1 1 with
  | none => reject w m 2
  | some i =>
    let trial := m + 2 ^ i
    match start w trial 1 1 with
    | none => reject w m 2
    | some j => ⟨0, trial + 2 ^ j, i, j⟩

/-- The only inputs to this fixture are the two scripts below. -/
def step (w m : Nat) (a : Command) : Change :=
  match a.op with
  | 0 | 4 => ⟨0, 0, 8, 8⟩
  | 1 => contiguous w m a.x a.y
  | 2 => if occupied m a.x then ⟨0, m - 2 ^ a.x, 8, 8⟩ else ⟨3, m, 8, 8⟩
  | 3 => pair w m
  | _ => ⟨3, m, 8, 8⟩

def report (w : Nat) (a : Command) (t : Change) : List Nat :=
  let f := freeBytes w t.mask
  let c := largest w t.mask
  [if t.reason = 0 then 1 else 0, t.reason, t.mask, t.first, t.second,
   f, c, percentage f c, f / w, if t.reason = 2 then a.x * w else 0]

def largeScript : List (Command × Nat) :=
  [(⟨0,0,0⟩,0), (⟨1,1,1⟩,1), (⟨1,1,1⟩,3), (⟨1,1,1⟩,7), (⟨1,1,1⟩,15),
   (⟨1,1,1⟩,31), (⟨1,1,1⟩,63), (⟨1,1,1⟩,127), (⟨1,1,1⟩,255), (⟨1,1,1⟩,255),
   (⟨2,0,0⟩,254), (⟨2,2,0⟩,250), (⟨2,4,0⟩,234), (⟨2,6,0⟩,170),
   (⟨1,2,1⟩,170), (⟨3,2,1⟩,175), (⟨4,0,0⟩,0), (⟨1,8,1⟩,255), (⟨4,0,0⟩,0)]

def smallScript : List (Command × Nat) :=
  [(⟨0,0,0⟩,0), (⟨1,1,1⟩,1), (⟨1,1,2⟩,5), (⟨1,1,2⟩,21), (⟨1,1,2⟩,85),
   (⟨1,1,2⟩,85), (⟨1,2,1⟩,85), (⟨3,2,1⟩,95), (⟨1,1,1⟩,127), (⟨3,2,1⟩,127),
   (⟨1,1,1⟩,255), (⟨2,7,0⟩,127), (⟨2,7,0⟩,127), (⟨4,0,0⟩,0),
   (⟨1,3,2⟩,7), (⟨1,2,2⟩,55), (⟨1,3,1⟩,55), (⟨4,0,0⟩,0),
   (⟨1,8,1⟩,255), (⟨4,0,0⟩,0)]

def masks (w m : Nat) : List Command → List Nat
  | [] => []
  | a :: rest =>
    let next := (step w m a).mask
    next :: masks w next rest

def balanced (w m : Nat) : Bool :=
  let taken := ((List.range 8).filter (occupied m)).length
  let f := freeBytes w m
  decide (m < 256 ∧ taken * w + f = 8 * w ∧ largest w m ≤ f ∧ f % w = 0)

/-- Each expected mask is checked against the preceding transition.
    Neither step nor the executable replay reads expected outputs. -/
def certify (w m : Nat) : List (Command × Nat) → Bool
  | [] => m == 0
  | (a, n) :: rest =>
    let t := step w m a
    t.mask == n && (balanced w n && ((t.reason == 0 || m == n) && certify w n rest))

theorem scriptExact (w m : Nat) (xs : List (Command × Nat)) (h : certify w m xs = true) :
    masks w m (xs.map Prod.fst) = xs.map Prod.snd := by
  induction xs generalizing m with
  | nil => rfl
  | cons entry xs ih =>
    rcases entry with ⟨a, n⟩
    simp only [certify, Bool.and_eq_true, beq_iff_eq] at h
    simp only [List.map_cons, masks, h.1, ih n h.2.2.2]

theorem largeCertified : certify full 0 largeScript = true := by decide

theorem smallCertified : certify small 0 smallScript = true := by decide

theorem largeTrace : masks full 0 (largeScript.map Prod.fst) = largeScript.map Prod.snd :=
  scriptExact _ _ _ largeCertified

theorem smallTrace : masks small 0 (smallScript.map Prod.fst) = smallScript.map Prod.snd :=
  scriptExact _ _ _ smallCertified

theorem alternating :
    runs full 170 = [⟨0,8388608⟩, ⟨16777216,25165824⟩,
                     ⟨33554432,41943040⟩, ⟨50331648,58720256⟩] := by decide

theorem fragmentation :
    freeBytes full 170 = 33554432 ∧ largest full 170 = 8388608 ∧
    percentage (freeBytes full 170) (largest full 170) = 75 := by decide

theorem shapeRefusal :
    let a : Command := ⟨1,2,1⟩
    report full a (step full 170 a) = [0,2,170,8,8,33554432,8388608,75,4,16777216] := by decide

theorem splitSuccess : pair full 170 = ⟨0,175,0,2⟩ ∧ freeBytes full 175 = 16777216 := by decide

theorem reborrow :
    runs full 0 = [⟨0,67108864⟩] ∧ contiguous full 0 8 1 = ⟨0,255,0,8⟩ ∧
    freeBytes full 255 = 0 ∧ percentage 0 0 = 101 := by decide

theorem badAlignment :
    contiguous small 85 1 2 = ⟨2,85,8,8⟩ ∧ contiguous small 85 1 1 = ⟨0,87,1,8⟩ := by decide

theorem secondFailure :
    start small 127 1 1 = some 7 ∧ start small 255 1 1 = none ∧
    pair small 127 = ⟨1,127,8,8⟩ ∧ contiguous small 127 1 1 = ⟨0,255,7,8⟩ := by decide

theorem duplicate : step small 127 ⟨2,7,0⟩ = ⟨3,127,8,8⟩ := by decide

theorem rounding :
    freeBytes small 55 = 12 ∧ largest small 55 = 8 ∧ percentage 12 8 = 33 ∧
    contiguous small 55 3 1 = ⟨2,55,8,8⟩ := by decide

end Fragment
