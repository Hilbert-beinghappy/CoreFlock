import Bytes

namespace Bytes

/-- Both the decision clause and all seven write frames use the same guard. -/
inductive Word where
  | phase | gen | seq | used | kind | incoming | ticket | index | value
  | num (n : Nat)

def Word.read (s : Ledger.Slot) (e : Request) : Word → Nat
  | .phase => s.phase
  | .gen => s.gen
  | .seq => s.seq
  | .used => s.used
  | .kind => e.kind
  | .incoming => e.gen
  | .ticket => e.seq
  | .index => e.index
  | .value => e.value
  | .num n => n

inductive Check where
  | eq (a b : Word)
  | lt (a b : Word)
  | le (a b : Word)
  | both (a b : Check)
  | either (a b : Check)

def Check.holds (s : Ledger.Slot) (e : Request) : Check → Prop
  | .eq a b => a.read s e = b.read s e
  | .lt a b => a.read s e < b.read s e
  | .le a b => a.read s e ≤ b.read s e
  | .both a b => a.holds s e ∧ b.holds s e
  | .either a b => a.holds s e ∨ b.holds s e

def allowed : Check :=
  .both (.eq .incoming .gen) (.both (.eq .ticket .seq) (.either
    (.both (.eq .phase (.num 3)) (.both (.lt .index .used) (.both (.lt .index (.num 4))
      (.either (.both (.eq .kind (.num 0)) (.eq .value (.num 0)))
               (.both (.eq .kind (.num 1)) (.le .value (.num 255)))))))
    (.both (.eq .phase (.num 4)) (.both (.eq .kind (.num 2))
      (.both (.eq .index (.num 0)) (.eq .value (.num 0)))))))

theorem allowedExact (s : Ledger.Slot) (e : Request) :
    allowed.holds s e ↔ permits s e := by rfl

theorem statusExact (s : Ledger.Slot) (p : Payload) (e : Request) (old ok : Nat) :
    ((ok = 0 ∨ ok = 1) ∧ (ok = 1 ↔ allowed.holds s e)) ↔ ok = (access s p e old).ok := by
  rw [allowedExact, decision]
  constructor
  · rintro ⟨bounds, accepted⟩
    split
    · rename_i h
      exact accepted.mpr h
    · rename_i h
      exact bounds.resolve_right (fun yes => h (accepted.mp yes))
  · intro h
    rw [h]
    split
    · rename_i a
      exact ⟨.inr rfl, iff_of_true rfl a⟩
    · rename_i a
      exact ⟨.inl rfl, iff_of_false (by decide) a⟩

def byteOut (ok : Nat) (e : Request) (i prior : Nat) : Nat :=
  if ok = 1 ∧ e.kind = 2 then 0
  else if ok = 1 ∧ e.kind = 1 ∧ e.index = i then e.value else prior

def readOut (ok : Nat) (p : Payload) (e : Request) (old : Nat) : Nat :=
  if ok = 1 ∧ e.kind = 0 then getByte p e.index else old

theorem wordsExact (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat) :
    let r := access s p e old
    r.payload.b0 = byteOut r.ok e 0 p.b0 ∧ r.payload.b1 = byteOut r.ok e 1 p.b1 ∧
    r.payload.b2 = byteOut r.ok e 2 p.b2 ∧ r.payload.b3 = byteOut r.ok e 3 p.b3 ∧
    r.readback = readOut r.ok p e old := by
  have yes : (access s p e old).ok = 1 ↔ permits s e :=
    ((statusExact s p e old _).mpr rfl).2.trans (allowedExact s e)
  simpa only [byteOut, readOut, updated, yes] using fieldsExact s p e old

theorem replyExact (r t : Reply) :
    r = t ↔ r.ok = t.ok ∧ r.payload.b0 = t.payload.b0 ∧ r.payload.b1 = t.payload.b1 ∧
    r.payload.b2 = t.payload.b2 ∧ r.payload.b3 = t.payload.b3 ∧ r.readback = t.readback := by
  rcases r with ⟨_, ⟨_, _, _, _⟩, _⟩
  rcases t with ⟨_, ⟨_, _, _, _⟩, _⟩
  simp [and_assoc]

def relation (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat) (r : Reply) : Prop :=
  ((r.ok = 0 ∨ r.ok = 1) ∧ (r.ok = 1 ↔ allowed.holds s e)) ∧
  r.payload.b0 = byteOut r.ok e 0 p.b0 ∧ r.payload.b1 = byteOut r.ok e 1 p.b1 ∧
  r.payload.b2 = byteOut r.ok e 2 p.b2 ∧ r.payload.b3 = byteOut r.ok e 3 p.b3 ∧
  r.readback = readOut r.ok p e old

theorem relationExact (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat) (r : Reply) :
    relation s p e old r ↔ r = access s p e old := by
  rw [relation, statusExact s p e old]
  constructor
  · rintro ⟨ok, fields⟩
    rw [ok] at fields
    obtain ⟨a, b, c, d, x⟩ := wordsExact s p e old
    refine (replyExact _ _).mpr ⟨ok, ?_⟩
    rw [a, b, c, d, x]
    exact fields
  · rintro rfl
    exact ⟨rfl, wordsExact s p e old⟩

inductive Clause where
  | status | decision | field (i : Fin 4) | readback
  deriving DecidableEq

def clauses : List Clause := [.status, .decision, .field 0, .field 1, .field 2, .field 3, .readback]

def Clause.holds (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat) (r : Reply) :
    Clause → Prop
  | .status => r.ok = 0 ∨ r.ok = 1
  | .decision => r.ok = 1 ↔ allowed.holds s e
  | .field i => getByte r.payload i.val = byteOut r.ok e i.val (getByte p i.val)
  | .readback => r.readback = readOut r.ok p e old

theorem clausesExact (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat) (r : Reply) :
    (∀ c ∈ clauses, c.holds s p e old r) ↔ r = access s p e old := by
  rw [← relationExact]
  have three : (3 : Fin 4).val = 3 := rfl
  simp [clauses, Clause.holds, relation, getByte, three, and_assoc]

inductive Behavior where
  | deny | fetch | store (i : Fin 4) | erase
  deriving DecidableEq

def behaviors : List Behavior := [.deny, .fetch, .store 0, .store 1, .store 2, .store 3, .erase]

def Behavior.applies (s : Ledger.Slot) (e : Request) : Behavior → Prop
  | .deny => ¬allowed.holds s e
  | .fetch => allowed.holds s e ∧ e.kind = 0
  | .store i => allowed.holds s e ∧ e.kind = 1 ∧ e.index = i.val
  | .erase => allowed.holds s e ∧ e.kind = 2

theorem complete (s : Ledger.Slot) (e : Request) :
    ∃ b ∈ behaviors, b.applies s e := by
  by_cases h : permits s e
  · have yes := (allowedExact s e).mpr h
    unfold permits at h
    have kinds : e.kind = 0 ∨ e.kind = 1 ∨ e.kind = 2 := by omega
    rcases kinds with k | k | k
    · exact ⟨.fetch, by decide, yes, k⟩
    · have member : ∀ i : Fin 4, Behavior.store i ∈ behaviors := by decide
      exact ⟨.store ⟨e.index, by omega⟩, member _, yes, k, rfl⟩
    · exact ⟨.erase, by decide, yes, k⟩
  · exact ⟨.deny, by decide, fun a => h ((allowedExact s e).mp a)⟩

theorem disjoint (s : Ledger.Slot) (e : Request) (a b : Behavior)
    (ha : a.applies s e) (hb : b.applies s e) : a = b := by
  cases a <;> cases b <;> simp only [Behavior.applies] at ha hb
  all_goals first
    | rfl
    | exact False.elim (ha hb.1)
    | exact False.elim (hb ha.1)
    | exact congrArg Behavior.store (Fin.ext (ha.2.2.symm.trans hb.2.2))
    | omega

theorem fieldFrame (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat) (i : Fin 4)
    (nw : ¬(Behavior.store i).applies s e) (ne : ¬Behavior.erase.applies s e) :
    getByte (access s p e old).payload i.val = getByte p i.val := by
  have h := (clausesExact s p e old _).mpr rfl
  have member : ∀ j : Fin 4, Clause.field j ∈ clauses := by decide
  have post := h (.field i) (member i)
  have yes := ((statusExact s p e old _).mpr rfl).2
  have noWrite : ¬((access s p e old).ok = 1 ∧ e.kind = 1 ∧ e.index = i.val) :=
    fun h => nw ⟨yes.mp h.1, h.2⟩
  have noErase : ¬((access s p e old).ok = 1 ∧ e.kind = 2) :=
    fun h => ne ⟨yes.mp h.1, h.2⟩
  simpa only [Clause.holds, byteOut, ite_eq_right noErase, ite_eq_right noWrite] using post

theorem readbackFrame (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat)
    (nr : ¬Behavior.fetch.applies s e) : (access s p e old).readback = old := by
  have yes := ((statusExact s p e old _).mpr rfl).2
  have noRead : ¬((access s p e old).ok = 1 ∧ e.kind = 0) :=
    fun h => nr ⟨yes.mp h.1, h.2⟩
  simpa only [readOut, ite_eq_right noRead] using (wordsExact s p e old).2.2.2.2

end Bytes
