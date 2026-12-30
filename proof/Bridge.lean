import Ledger

namespace Ledger

/-- Conditions for an accepted transition, shared with the ACSL renderer. -/
inductive Word where
  | gen | seq | incoming | ticket | kind | size
  | num (n : Nat)
  | succ (x : Word)

def Word.read (s : Slot) (e : Event) : Word → Nat
  | .gen => s.gen
  | .seq => s.seq
  | .incoming => e.gen
  | .ticket => e.seq
  | .kind => e.kind
  | .size => e.size
  | .num n => n
  | .succ x => x.read s e + 1

inductive Check where
  | le (x y : Word)
  | eq (x y : Word)
  | both (a b : Check)
  | branch (k : Nat) (a b : Check)

def Check.holds (s : Slot) (e : Event) : Check → Prop
  | .le x y => x.read s e ≤ y.read s e
  | .eq x y => x.read s e = y.read s e
  | .both a b => a.holds s e ∧ b.holds s e
  | .branch k a b => if e.kind = k then a.holds s e else b.holds s e

def tag : Check :=
  .branch 0
    (.both (.le (.succ .gen) (.num limit))
      (.both (.eq .incoming (.succ .gen))
        (.both (.eq .ticket (.num 0))
          (.both (.le (.num 1) .size) (.le .size (.num 4))))))
    (.both (.eq .incoming .gen) (.both (.eq .size (.num 0))
      (.branch 4
        (.both (.le (.succ .seq) (.num limit)) (.eq .ticket (.succ .seq)))
        (.eq .ticket .seq))))

theorem tagRefines (s : Slot) (e : Event) : tag.holds s e ↔ matchesTag s e := by
  simp only [tag, Check.holds, Word.read, matchesTag, Nat.succ_le_iff, Nat.add_one]

abbrev Edge := Nat × Nat × Nat
def edges : List Edge :=
  (List.range 7).flatMap fun p =>
    (List.range 10).filterMap fun k =>
      if route p k = p then none else some (p, k, route p k)

def lookup (p k : Nat) : List Edge → Nat
  | [] => p
  | (fromPhase, action, dest) :: rest =>
    if p = fromPhase ∧ k = action then dest else lookup p k rest

def contractRoute (p k : Nat) : Nat := if k < 10 then lookup p k edges else p

theorem routeRefines (p k : Nat) (hp : p < 7) : contractRoute p k = route p k := by
  by_cases hk : k < 10
  · have h : ∀ i : Fin 7, ∀ j : Fin 10, lookup i.val j.val edges = route i.val j.val := by
      decide
    exact (ite_eq_left hk).trans (h ⟨p, hp⟩ ⟨k, hk⟩)
  · simp only [contractRoute, ite_eq_right hk]
    unfold route
    split <;> omega

def relation (s : Slot) (e : Event) (r : Nat) (t : Slot) : Prop :=
  let q := contractRoute s.phase e.kind
  let grant := tag.holds s e ∧ q ≠ s.phase
  (r = 1 ↔ grant) ∧ (r = 0 ∨ r = 1) ∧
    (r = 0 → t = s) ∧ (r = 1 → t.phase = q ∧ t.gen = e.gen ∧ t.seq = e.seq ∧
      t.used = (if q = 0 then 0 else if e.kind = 0 then e.size else s.used))

theorem relationExact (s : Slot) (e : Event) (r : Nat) (t : Slot) (hp : s.phase < 7) :
    relation s e r t ↔ (r = (if accepts s e then 1 else 0) ∧ t = step s e) := by
  unfold relation
  dsimp only
  rw [routeRefines _ _ hp, tagRefines]
  by_cases ok : accepts s e
  · have good : matchesTag s e ∧ route s.phase e.kind ≠ s.phase := ok
    simp only [step, ite_eq_left ok]
    constructor
    · rintro ⟨hr, _, _, ht⟩
      exact ⟨hr.mpr good, Slot.ext_iff.mpr (ht (hr.mpr good))⟩
    · rintro ⟨rfl, rfl⟩
      exact ⟨iff_of_true rfl good, .inr rfl, by simp, fun _ => ⟨rfl, rfl, rfl, rfl⟩⟩
  · have bad : ¬(matchesTag s e ∧ route s.phase e.kind ≠ s.phase) := ok
    simp only [step, ite_eq_right ok, bad, iff_false]
    constructor
    · rintro ⟨hn, hr, ht, _⟩
      have hz := hr.resolve_right hn
      exact ⟨hz, ht hz⟩
    · rintro ⟨rfl, rfl⟩
      simp

def Word.acsl : Word → String
  | .gen => "g"
  | .seq => "n"
  | .incoming => "eg"
  | .ticket => "en"
  | .kind => "k"
  | .size => "len"
  | .num n => toString n
  | .succ x => "(" ++ x.acsl ++ " + 1)"

def Check.acsl : Check → String
  | .le x y => "(" ++ x.acsl ++ " <= " ++ y.acsl ++ ")"
  | .eq x y => "(" ++ x.acsl ++ " == " ++ y.acsl ++ ")"
  | .both a b => "(" ++ a.acsl ++ " && " ++ b.acsl ++ ")"
  | .branch k a b => "((k == " ++ toString k ++ ") ? " ++ a.acsl ++ " : " ++ b.acsl ++ ")"

def acslLogic : String :=
  let body := edges.foldr (fun (p, k, q) tail =>
    "    (p == " ++ toString p ++ " && k == " ++ toString k ++ ") ? " ++
    toString q ++ " :\n" ++ tail) "    p;"
  String.intercalate "\n" [
    "/*@ logic integer cf_route(integer p, integer k) =",
    "    k >= 10 ? p :", body,
    "    predicate cf_tag(integer g, integer n, integer k, integer eg, integer en, integer len) =",
    "    " ++ tag.acsl ++ ";", "*/"]


inductive Clause where
  | range | accepted | refusedFrame | commitFrame

def Clause.holds (s : Slot) (e : Event) (r : Nat) (t : Slot) : Clause → Prop
  | .range => r = 0 ∨ r = 1
  | .accepted => r = 1 ↔ tag.holds s e ∧ contractRoute s.phase e.kind ≠ s.phase
  | .refusedFrame => r = 0 → t.phase = s.phase ∧ t.gen = s.gen ∧ t.seq = s.seq ∧ t.used = s.used
  | .commitFrame => r = 1 → t.phase = contractRoute s.phase e.kind ∧
      t.gen = e.gen ∧ t.seq = e.seq ∧ t.used = (if t.phase = 0 then 0 else
        if e.kind = 0 then e.size else s.used)

def clauses : List Clause := [.range, .accepted, .refusedFrame, .commitFrame]

theorem clausesExact (s : Slot) (e : Event) (r : Nat) (t : Slot) (hp : s.phase < 7) :
    (∀ c ∈ clauses, c.holds s e r t) ↔ (r = (if accepts s e then 1 else 0) ∧ t = step s e) := by
  rw [← relationExact s e r t hp]
  constructor
  · intro h
    have frame := h .refusedFrame (by simp [clauses])
    have commit := h .commitFrame (by simp [clauses])
    refine ⟨h .accepted (by simp [clauses]), h .range (by simp [clauses]),
      fun hz => Slot.ext_iff.mpr (frame hz), ?_⟩
    intro ho
    obtain ⟨hq, hg, hn, hu⟩ := commit ho
    exact ⟨hq, hg, hn, by rw [← hq]; exact hu⟩
  · rintro ⟨ok, bounds, frame, commit⟩ c _
    cases c with
    | range => exact bounds
    | accepted => exact ok
    | refusedFrame => exact fun hz => Slot.ext_iff.mp (frame hz)
    | commitFrame =>
      intro ho
      obtain ⟨hq, hg, hn, hu⟩ := commit ho
      exact ⟨hq, hg, hn, by rw [hq]; exact hu⟩

def Clause.acsl : Clause → String
  | .range => r"\result == 0 || \result == 1"
  | .accepted => r"(\result == 1) <==> (cf_tag(\old(s->gen),\old(s->seq),e.kind,e.gen,e.seq,e.size) && cf_route(\old(s->phase),e.kind) != \old(s->phase))"
  | .refusedFrame => r"\result == 0 ==> (s->phase == \old(s->phase) && s->gen == \old(s->gen) && s->seq == \old(s->seq) && s->used == \old(s->used))"
  | .commitFrame => r"\result == 1 ==> (s->phase == cf_route(\old(s->phase),e.kind) && s->gen == e.gen && s->seq == e.seq && s->used == (s->phase == 0 ? 0 : (e.kind == 0 ? e.size : \old(s->used))))"

def acslRules : String :=
  String.intercalate "\n" ([
    acslLogic,
    r"/*@ assigns \nothing;",
    r"    ensures \result == cf_route(p,k);",
    "*/",
    r"/*@ assigns \nothing;",
    r"    ensures \result == 0 || \result == 1;",
    r"    ensures (\result == 1) <==> cf_tag(g,n,e.kind,e.gen,e.seq,e.size);",
    "*/",
    r"/*@ requires \valid(s);",
    "    assigns *s;"] ++
    clauses.map (fun c => "    ensures " ++ c.acsl ++ ";") ++ ["*/"])

/-- The injected refusal-frame defect demands a changed length after rejection. -/
theorem refusalWitness :
    let e : Event := ⟨0, 1, 0, 5⟩
    let t := step empty e
    relation empty e 0 t ∧ ¬((0 : Nat) = 0 → t.used ≠ empty.used) := by
  refine ⟨(relationExact empty _ 0 _ (by decide)).mpr ⟨rfl, rfl⟩, ?_⟩
  exact fun h => h rfl rfl

end Ledger
