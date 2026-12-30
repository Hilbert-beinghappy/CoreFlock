import Lease

namespace Lease

/-- Row-major finite metadata. High bits select the mode, low four the slot command. -/
abbrev Cell := Fin 13

def pack (p : Nat × Nat) := p.1 * 16 + p.2
def table (i j : Cell) := pack (route i.val j.val)
def phaseTable (i : Cell) := phase i.val

def code (m k : Nat) : Nat :=
  if hi : m < 13 then
    if hj : k < 13 then table ⟨m, hi⟩ ⟨k, hj⟩ else pack (m, 10)
  else pack (m, 10)

def phaseCode (m : Nat) := if h : m < 13 then phaseTable ⟨m, h⟩ else 0

theorem outside (m k : Nat) (out : m ≥ 13 ∨ k ≥ 13) : route m k = (m, 10) := by
  unfold route
  split <;> first | rfl | omega

theorem codeExact (m k : Nat) : code m k = pack (route m k) := by
  unfold code
  split
  · split
    · rfl
    · rw [outside m k (by omega)]
  · rw [outside m k (by omega)]

theorem phaseExact (m : Nat) : phaseCode m = phase m := by
  unfold phaseCode
  split
  · rfl
  · unfold phase
    split <;> first | rfl | omega

theorem opBound (m k : Nat) : (route m k).2 ≤ 10 := by
  unfold route
  split <;> omega

theorem codeBound (m k : Nat) (hm : m ≤ 12) : code m k ≤ 202 := by
  rw [codeExact, pack]
  have h1 := opBound m k
  have h2 := modeBound m k hm
  omega

theorem unpack (m k : Nat) :
    code m k / 16 = (route m k).1 ∧ code m k % 16 = (route m k).2 := by
  rw [codeExact, pack]
  have := opBound m k
  omega

def target (m b k : Nat) := if k = 8 ∧ m = 8 ∧ b = Ledger.limit then 12 else code m k / 16

theorem targetExact (m b k : Nat) : target m b k = nextMode m k b := by
  rw [target, nextMode, (unpack m k).1]

theorem idleOp (p : Nat) : Ledger.route p 10 = p := by
  unfold Ledger.route
  split <;> omega

theorem slotMap (m k : Nat) :
    let p := route m k
    Ledger.route (phase m) p.2 = phase p.1 ∧
    (p.2 = 10 ∨ phase p.1 ≠ phase m) ∧ (p.1 = m → p.2 = 10) := by
  unfold route
  split <;> first | exact ⟨idleOp _, .inl rfl, fun _ => rfl⟩ | simp_all [phase, Ledger.route]

def fresh (g n op : Nat) : Prop :=
  (op = 0 → g < Ledger.limit) ∧ (op = 4 → n < Ledger.limit)

theorem tagExact (s : Ledger.Slot) (op : Nat) :
    Ledger.matchesTag s (localEvent s op) ↔ fresh s.gen s.seq op := by
  unfold localEvent
  split <;> (try split) <;> simp_all [Ledger.matchesTag, fresh]

theorem exhausted (s : State) (k : Nat) (hs : valid s)
    (bad : ¬fresh s.slot.gen s.slot.seq (route s.mode k).2) :
    (advance s k).slot.phase ≠ phase (advance s k).mode := by
  have deny : ¬Ledger.accepts s.slot (localEvent s.slot (route s.mode k).2) :=
    fun h => bad ((tagExact _ _).mp h.1)
  have diff := (slotMap s.mode k).2.1.resolve_left (by
    intro h
    simp [h, fresh] at bad)
  simp only [advance, Ledger.refusal _ _ deny, phaseAfter, hs.2.2.2.2]
  exact Ne.symm diff

theorem readyPhase (s : State) (k : Nat) (hs : valid s)
    (room : fresh s.slot.gen s.slot.seq (route s.mode k).2) :
    (advance s k).slot.phase = phase (advance s k).mode := by
  have proj := (slotMap s.mode k).1
  rw [← hs.2.2.2.2] at proj
  have tag := (tagExact _ _).mpr room
  have kind (op : Nat) : (localEvent s.slot op).kind = op := by
    unfold localEvent
    split <;> (try split) <;> simp_all
  simp only [advance, phaseAfter, Ledger.step, Ledger.accepts, tag, true_and, kind]
  split
  · exact proj
  · rename_i h
    have same : Ledger.route s.slot.phase (route s.mode k).2 = s.slot.phase := by omega
    exact same.symm.trans proj

theorem unchanged (s : State) (k : Nat) :
    advance s k = s ↔ nextMode s.mode k s.boot = s.mode ∧ k ≠ 9 := by
  constructor
  · intro h
    refine ⟨congrArg State.mode h, ?_⟩
    have b := congrArg State.boot h
    intro hk
    simp [advance, hk] at b
  · rintro ⟨same, notBoot⟩
    have raw : (route s.mode k).1 = s.mode := by
      unfold nextMode at same
      split at same <;> first | exact same | omega
    have idle := (slotMap s.mode k).2.2 raw
    simp [advance, same, notBoot, idle, localEvent, Ledger.step, Ledger.accepts, idleOp]

def commits (s : State) (e : Event) : Prop :=
  e.evidence = 1 ∧ e.boot = s.boot ∧ e.gen = s.slot.gen ∧ window s.boot e.kind ∧
  fresh s.slot.gen s.slot.seq (code s.mode e.kind % 16) ∧
  (target s.mode s.boot e.kind ≠ s.mode ∨ e.kind = 9)

theorem commitExact (s : State) (e : Event) (hs : valid s) :
    commits s e ↔ step s e ≠ s := by
  rw [commits, targetExact, (unpack s.mode e.kind).2]
  have link : (advance s e.kind).slot.phase = phase (advance s e.kind).mode ↔
      fresh s.slot.gen s.slot.seq (route s.mode e.kind).2 := by
    constructor
    · intro h
      by_cases room : fresh s.slot.gen s.slot.seq (route s.mode e.kind).2
      · exact room
      · exact (exhausted s e.kind hs room h).elim
    · exact readyPhase s e.kind hs
  unfold step
  split
  · rename_i h
    obtain ⟨ha, hb, hg, hw, hp⟩ := h
    simp only [ha, hb, hg, hw, link.mp hp, true_and, ne_eq, unchanged]
    omega
  · rename_i h
    exact iff_of_false (fun ⟨a, b, g, w, room, _⟩ => h ⟨a, b, g, w, link.mpr room⟩)
      (fun neq => neq rfl)

def bootWord (b k : Nat) := if k = 9 then b + 1 else b
def genWord (g op : Nat) := if op = 0 then g + 1 else g
def sizeWord (op : Nat) := if op = 0 then 4 else 0
def usedWord (u op p : Nat) := if p = 0 then 0 else if op = 0 then 4 else u

theorem localWords (s : Ledger.Slot) (op : Nat) :
    localEvent s op = ⟨op, genWord s.gen op, newSeq op s.seq, sizeWord op⟩ := by
  by_cases h : op = 0
  · subst op; rfl
  by_cases j : op = 4
  · subst op; rfl
  simp [localEvent, genWord, newSeq, sizeWord, h, j]

theorem safeWords (s : State) (e : Event) (hs : valid s) (yes : commits s e) :
    let op := code s.mode e.kind % 16
    bootWord s.boot e.kind ≤ Ledger.limit ∧ genWord s.slot.gen op ≤ Ledger.limit ∧
    newSeq op s.slot.seq ≤ Ledger.limit ∧ sizeWord op ≤ 4 := by
  obtain ⟨_, _, _, w, f, _⟩ := yes
  have g := hs.2.2.2.1.2.1
  have n := hs.2.2.2.1.2.2.1
  unfold window at w
  unfold fresh at f
  simp only [bootWord, genWord, newSeq, sizeWord]
  constructor
  · split <;> omega
  constructor
  · split <;> omega
  constructor
  · split <;> (try split) <;> omega
  · split <;> omega

def output (s : State) (e : Event) : State :=
  let op := code s.mode e.kind % 16
  let m := target s.mode s.boot e.kind
  let p := phaseCode m
  ⟨m, bootWord s.boot e.kind,
    ⟨p, genWord s.slot.gen op, newSeq op s.slot.seq, usedWord s.slot.used op p⟩⟩

theorem outputExact (s : State) (e : Event) (hs : valid s) (yes : commits s e) :
    output s e = step s e := by
  have tag := yes.2.2.2.2.1
  rw [(unpack s.mode e.kind).2] at tag
  have link := readyPhase s e.kind hs tag
  have ok : permitted s e := ⟨yes.1, yes.2.1, yes.2.2.1, yes.2.2.2.1, link⟩
  rw [step, ite_eq_left ok]
  simp only [output, targetExact, phaseExact, (unpack s.mode e.kind).2, advance, bootWord]
  have used : s.slot.phase = 0 → s.slot.used = 0 := hs.2.2.2.1.2.2.2.2.1.mp
  rcases (slotMap s.mode e.kind).2.1 with idle | diff
  · have proj := (slotMap s.mode e.kind).1
    rw [idle, idleOp] at proj
    simp only [idle, phaseAfter, ← proj, ← hs.2.2.2.2]
    have u : usedWord s.slot.used 10 s.slot.phase = s.slot.used := by
      by_cases h : s.slot.phase = 0
      · simp [usedWord, h, used h]
      · simp [usedWord, h]
    simp [u, genWord, newSeq, localEvent, Ledger.step, Ledger.accepts, idleOp]
  · have proj := (slotMap s.mode e.kind).1
    rw [← hs.2.2.2.2] at proj diff
    have grant : Ledger.accepts s.slot (localEvent s.slot (route s.mode e.kind).2) :=
      ⟨(tagExact _ _).mpr tag, by simp only [localWords, proj]; exact diff⟩
    rw [Ledger.step, ite_eq_left grant, localWords]
    simp only [phaseAfter, proj, usedWord, sizeWord]
    split <;> (try split) <;> simp_all

def relation (s : State) (e : Event) (r : Nat) (t : State) : Prop :=
  (r = 0 ∨ r = 1) ∧ (r = 1 ↔ commits s e) ∧
  (r = 0 → t = s) ∧ (r = 1 → t = output s e)

theorem relationExact (s : State) (e : Event) (r : Nat) (t : State) (hs : valid s) :
    relation s e r t ↔ (r = (if step s e = s then 0 else 1) ∧ t = step s e) := by
  unfold relation
  by_cases h : step s e = s
  · have no : ¬commits s e := fun yes => (commitExact s e hs).mp yes h
    simp only [h, no, iff_false]
    constructor
    · rintro ⟨bits, deny, frame, _⟩
      have hz := bits.resolve_right deny
      exact ⟨hz, frame hz⟩
    · rintro ⟨rfl, rfl⟩; simp
  · have yes := (commitExact s e hs).mpr h
    simp only [ite_eq_right h, yes, iff_true, outputExact s e hs yes]
    constructor
    · rintro ⟨_, hr, _, commit⟩; exact ⟨hr, commit hr⟩
    · rintro ⟨rfl, rfl⟩; simp

inductive Clause where
  | status | decision | refusal | success

def clauses := [Clause.status, .decision, .refusal, .success]

def Clause.holds (s : State) (e : Event) (r : Nat) (t : State) : Clause → Prop
  | .status => r = 0 ∨ r = 1
  | .decision => r = 1 ↔ commits s e
  | .refusal => r = 0 → t = s
  | .success => r = 1 → t = output s e

theorem clausesExact (s : State) (e : Event) (r : Nat) (t : State) (hs : valid s) :
    (∀ c ∈ clauses, c.holds s e r t) ↔ (r = (if step s e = s then 0 else 1) ∧ t = step s e) := by
  rw [← relationExact s e r t hs]
  simp [clauses, Clause.holds, relation]

end Lease
