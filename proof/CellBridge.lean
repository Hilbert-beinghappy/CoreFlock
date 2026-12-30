import Bridge
import BytesBridge

namespace Cell

def bit (w : Bool) : Nat := if w then 1 else 0

theorem bitExact (w : Bool) (n : Nat) :
    bit w = n ↔ n ≤ 1 ∧ (w = true ↔ n = 1) := by
  cases w <;> simp [bit] <;> omega

def sends (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) : Prop :=
  op = 0 ∧ e.index = 0 ∧ (e.kind = 8 → c.wiped = true)

inductive Behavior where
  | blocked | step | access
  deriving DecidableEq

def behaviors : List Behavior := [.blocked, .step, .access]

def Behavior.applies (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) : Behavior → Prop
  | .blocked => ¬sends c op e ∧ op ≠ 1
  | .step => sends c op e
  | .access => op = 1

theorem complete (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) :
    ∃ b ∈ behaviors, b.applies c op e := by
  by_cases a : sends c op e
  · exact ⟨.step, by decide, a⟩
  by_cases d : op = 1
  · exact ⟨.access, by decide, d⟩
  exact ⟨.blocked, by decide, a, d⟩

theorem disjoint (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) (a b : Behavior)
    (x : a.applies c op e) (y : b.applies c op e) : a = b := by
  cases a <;> cases b <;> simp only [Behavior.applies] at x y
  all_goals first
    | rfl
    | exact False.elim (x.1 y)
    | exact False.elim (y.1 x)
    | exact False.elim (x.2 y)
    | exact False.elim (y.2 x)
    | unfold sends at *; omega

def granted (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) : Prop :=
  (sends c op e ∧ Ledger.tag.holds c.slot (Bytes.event e) ∧
    Ledger.contractRoute c.slot.phase e.kind ≠ c.slot.phase) ∨
  (op = 1 ∧ Bytes.allowed.holds c.slot e)

def nextPhase (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) (ok : Nat) : Nat :=
  if op = 0 ∧ ok = 1 then Ledger.contractRoute c.slot.phase e.kind else c.slot.phase

/-- The length clause reads the post-state phase q, also constrained independently. -/
def output (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) (ok q : Nat) : Bytes.Outcome :=
  let commit := op = 0 ∧ ok = 1
  let slot : Ledger.Slot :=
    ⟨nextPhase c op e ok, if commit then e.gen else c.slot.gen,
     if commit then e.seq else c.slot.seq,
     if commit then (if q = 0 then 0 else if e.kind = 0 then e.value else c.slot.used)
     else c.slot.used⟩
  let payload : Bytes.Payload :=
    if op = 1 then
      ⟨Bytes.byteOut ok e 0 c.payload.b0, Bytes.byteOut ok e 1 c.payload.b1,
       Bytes.byteOut ok e 2 c.payload.b2, Bytes.byteOut ok e 3 c.payload.b3⟩
    else c.payload
  let wiped := if commit then false else
    if op = 1 then (if ok = 1 ∧ e.kind = 2 then true else c.wiped) else c.wiped
  ⟨ok, if op = 1 then Bytes.readOut ok c.payload e Ledger.limit else Ledger.limit,
   ⟨slot, payload, wiped⟩⟩

inductive Clause where
  | status | decision | phase | gen | seq | used | field (i : Fin 4) | wiped | readback
  deriving DecidableEq

def clauses : List Clause :=
  [.status, .decision, .phase, .gen, .seq, .used, .field 0, .field 1, .field 2, .field 3,
   .wiped, .readback]

def Clause.holds (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) (r : Bytes.Outcome)
    (k : Clause) : Prop :=
  let t := output c op e r.ok r.cell.slot.phase
  match k with
  | .status => r.ok = 0 ∨ r.ok = 1
  | .decision => r.ok = 1 ↔ granted c op e
  | .phase => r.cell.slot.phase = t.cell.slot.phase
  | .gen => r.cell.slot.gen = t.cell.slot.gen
  | .seq => r.cell.slot.seq = t.cell.slot.seq
  | .used => r.cell.slot.used = t.cell.slot.used
  | .field i => Bytes.getByte r.cell.payload i.val = Bytes.getByte t.cell.payload i.val
  | .wiped => bit r.cell.wiped = bit t.cell.wiped
  | .readback => r.readback = t.readback

theorem fieldsExact (r t : Bytes.Outcome) :
    r = t ↔ r.ok = t.ok ∧ r.cell.slot.phase = t.cell.slot.phase ∧
    r.cell.slot.gen = t.cell.slot.gen ∧ r.cell.slot.seq = t.cell.slot.seq ∧
    r.cell.slot.used = t.cell.slot.used ∧ r.cell.payload.b0 = t.cell.payload.b0 ∧
    r.cell.payload.b1 = t.cell.payload.b1 ∧ r.cell.payload.b2 = t.cell.payload.b2 ∧
    r.cell.payload.b3 = t.cell.payload.b3 ∧ bit r.cell.wiped = bit t.cell.wiped ∧
    r.readback = t.readback := by
  have inj (a b : Bool) : bit a = bit b ↔ a = b := by cases a <;> cases b <;> decide
  rcases r with ⟨_, _, ⟨⟨_, _, _, _⟩, ⟨_, _, _, _⟩, _⟩⟩
  rcases t with ⟨_, _, ⟨⟨_, _, _, _⟩, ⟨_, _, _, _⟩, _⟩⟩
  simp [inj, and_assoc, and_left_comm, and_comm]

theorem packed (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) (r : Bytes.Outcome) :
    (∀ k ∈ clauses, k.holds c op e r) ↔
    (r.ok = 0 ∨ r.ok = 1) ∧ (r.ok = 1 ↔ granted c op e) ∧
    r = output c op e r.ok r.cell.slot.phase := by
  rw [fieldsExact]
  have three : (3 : Fin 4).val = 3 := rfl
  simp [clauses, Clause.holds, Bytes.getByte, three, output]

theorem modelOutput (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) (hp : c.slot.phase < 7) :
    let r := Bytes.operate c op e
    (r.ok = 0 ∨ r.ok = 1) ∧ (r.ok = 1 ↔ granted c op e) ∧
    r = output c op e r.ok r.cell.slot.phase := by
  by_cases a : op = 0
  · subst op
    have gate : granted c 0 e ↔ Bytes.gate c e := by
      simp [granted, sends, Ledger.tagRefines, Ledger.routeRefines _ _ hp,
        Bytes.gate, Ledger.accepts, Bytes.event, and_assoc]
    by_cases g : Bytes.gate c e
    · simp only [Bytes.operate, Bytes.advance, ite_eq_left g, Ledger.step, ite_eq_left g.2.2]
      by_cases q : Ledger.route c.slot.phase e.kind = 0 <;>
        simp [gate.mpr g, output, nextPhase, Ledger.routeRefines _ _ hp, Bytes.event, q]
      by_cases k : e.kind = 0 <;> simp [k]
    · simp [Bytes.operate, Bytes.advance, g, mt gate.mp g, output, nextPhase]
  by_cases d : op = 1
  · subst op
    have allow : granted c 1 e ↔ Bytes.allowed.holds c.slot e := by simp [granted, sends]
    have h := (Bytes.statusExact c.slot c.payload e Ledger.limit _).mpr rfl
    refine ⟨h.1, h.2.trans allow.symm, ?_⟩
    obtain ⟨f0, f1, f2, f3, rd⟩ := Bytes.wordsExact c.slot c.payload e Ledger.limit
    exact (fieldsExact _ _).mpr ⟨rfl, rfl, rfl, rfl, rfl, f0, f1, f2, f3, rfl, rd⟩
  simp [Bytes.operate, a, d, granted, sends, output, nextPhase]

theorem clausesExact (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) (r : Bytes.Outcome)
    (hp : c.slot.phase < 7) :
    (∀ k ∈ clauses, k.holds c op e r) ↔ r = Bytes.operate c op e := by
  rw [packed]
  have t := modelOutput c op e hp
  constructor
  · rintro ⟨status, accepted, post⟩
    have ok : r.ok = (Bytes.operate c op e).ok := by
      by_cases g : granted c op e
      · exact (accepted.mpr g).trans (t.2.1.mpr g).symm
      · exact (status.resolve_right (mt accepted.mp g)).trans
          (t.1.resolve_right (mt t.2.1.mp g)).symm
    have ph : r.cell.slot.phase = nextPhase c op e r.ok :=
      congrArg (fun x : Bytes.Outcome => x.cell.slot.phase) post
    have q : (Bytes.operate c op e).cell.slot.phase = nextPhase c op e (Bytes.operate c op e).ok :=
      congrArg (fun x : Bytes.Outcome => x.cell.slot.phase) t.2.2
    rw [ok] at ph
    calc
      r = output c op e r.ok r.cell.slot.phase := post
      _ = output c op e (Bytes.operate c op e).ok (Bytes.operate c op e).cell.slot.phase := by
        rw [ok, ph.trans q.symm]
      _ = Bytes.operate c op e := t.2.2.symm
  · rintro rfl
    exact t

theorem stepCall (c : Bytes.Cell) (e : Bytes.Request) (ok : Nat) (s : Ledger.Slot)
    (hp : c.slot.phase < 7) (a : Behavior.step.applies c 0 e)
    (post : ∀ k ∈ Ledger.clauses, k.holds c.slot (Bytes.event e) ok s) :
    Bytes.operate c 0 e = ⟨ok, Ledger.limit, ⟨s, c.payload, if ok = 1 then false else c.wiped⟩⟩ := by
  obtain ⟨rfl, rfl⟩ := (Ledger.clausesExact _ _ _ _ hp).mp post
  have gate : Bytes.gate c e ↔ Ledger.accepts c.slot (Bytes.event e) :=
    ⟨fun h => h.2.2, fun h => ⟨a.2.1, a.2.2, h⟩⟩
  by_cases h : Ledger.accepts c.slot (Bytes.event e)
  · simp [Bytes.operate, Bytes.advance, gate, h]
  · simp [Bytes.operate, Bytes.advance, gate, h, Ledger.step]

theorem accessCall (c : Bytes.Cell) (e : Bytes.Request) (r : Bytes.Reply)
    (post : ∀ k ∈ Bytes.clauses, k.holds c.slot c.payload e Ledger.limit r) :
    Bytes.operate c 1 e =
      ⟨r.ok, r.readback, ⟨c.slot, r.payload, if r.ok = 1 ∧ e.kind = 2 then true else c.wiped⟩⟩ := by
  rw [(Bytes.clausesExact _ _ _ _ _).mp post]
  rfl

theorem blockedFrame (c : Bytes.Cell) (op : Nat) (e : Bytes.Request)
    (h : Behavior.blocked.applies c op e) :
    Bytes.operate c op e = ⟨0, Ledger.limit, c⟩ := by
  by_cases a : op = 0
  · have no : ¬Bytes.gate c e := fun g => h.1 ⟨a, g.1, g.2.1⟩
    simp [Bytes.operate, a, Bytes.advance, no]
  · simp [Bytes.operate, a, h.2]

theorem refusalFrame (c : Bytes.Cell) (op : Nat) (e : Bytes.Request)
    (h : (Bytes.operate c op e).ok = 0) :
    Bytes.operate c op e = ⟨0, Ledger.limit, c⟩ := by
  by_cases a : op = 0
  · by_cases g : Bytes.gate c e <;> simp [Bytes.operate, a, Bytes.advance, g] at h ⊢
  by_cases d : op = 1
  · by_cases g : Bytes.permits c.slot e
    · simp [Bytes.operate, d, Bytes.decision, g] at h
    · simp [Bytes.operate, d, Bytes.access, g]
  simp [Bytes.operate, a, d]

theorem initialized :
    let c : Bytes.Cell := ⟨⟨0,0,0,0⟩, ⟨0,0,0,0⟩, false⟩
    c = Bytes.empty ∧ bit c.wiped = 0 ∧ Bytes.safe c := ⟨rfl, rfl, Bytes.initialSafe⟩

theorem preserves (c : Bytes.Cell) (op : Nat) (e : Bytes.Request) (r : Bytes.Outcome)
    (hc : Bytes.safe c) (post : ∀ k ∈ clauses, k.holds c op e r) :
    Bytes.safe r.cell := by
  rw [(clausesExact c op e r (Nat.lt_succ_of_le hc.1.1)).mp post]
  exact Bytes.operateSafe c op e hc

theorem independent (b : Bytes.Pool) (i op : Nat) (e : Bytes.Request)
    (hc : Bytes.safe b.left ∧ Bytes.safe b.right) :
    let t := (Bytes.applyAt b i op e).1
    (Bytes.safe t.left ∧ Bytes.safe t.right) ∧
      (i ≠ 0 → t.left = b.left) ∧ (i ≠ 1 → t.right = b.right) :=
  ⟨Bytes.poolSafe _ _ _ _ hc, Bytes.otherCell _ _ _ _⟩

/-- Stop granting. Supply completion and local drain evidence before the matching actions. -/
def recover (c : Bytes.Cell) : Bytes.Cell :=
  ([(0,6), (0,5), (0,9), (1,2), (0,8)] : List (Nat × Nat)).foldl
    (fun t a => (Bytes.operate t a.1 ⟨a.2, t.slot.gen, t.slot.seq, 0, 0⟩).cell) c

theorem closeProgress (c : Bytes.Cell) (hc : Bytes.safe c) :
    recover c = ⟨⟨0, c.slot.gen, c.slot.seq, 0⟩, Bytes.zero, false⟩ := by
  rcases c with ⟨⟨p, g, n, u⟩, b, w⟩
  have hp : p ≤ 6 := hc.1.1
  have free : p = 0 → b = Bytes.zero ∧ w = false ∧ u = 0 := by
    intro h
    refine ⟨hc.2.2.1 (.inl h), ?_, hc.1.2.2.2.2.1.mp h⟩
    cases hw : w
    · rfl
    · have bad : p = 4 := (hc.2.2.2 hw).1
      omega
  have phases : p = 0 ∨ p = 1 ∨ p = 2 ∨ p = 3 ∨ p = 4 ∨ p = 5 ∨ p = 6 := by omega
  rcases phases with h | h | h | h | h | h | h <;> subst p <;>
    simp [recover, Bytes.operate, Bytes.advance, Bytes.gate, Bytes.event,
      Bytes.access, Bytes.permits, Ledger.step, Ledger.accepts, Ledger.matchesTag, Ledger.route]
  obtain ⟨rfl, rfl, rfl⟩ := free rfl
  simp

end Cell
