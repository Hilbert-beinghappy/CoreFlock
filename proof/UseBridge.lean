import Use

namespace Use

/-- The grant revision belongs to the issuer. The operation sequence is
    read from the current slot only when the controller applies the verdict. -/
inductive Word where
  | phase | gen | used | slot | owner | revision | now
  | target | subject | generation | version | size | deadline | grant | holder
  | num (n : Nat)

def Word.read (s : Ledger.Slot) (c : Scope) (e : Evidence) : Word → Nat
  | .phase => s.phase
  | .gen => s.gen
  | .used => s.used
  | .slot => c.slot
  | .owner => c.owner
  | .revision => c.revision
  | .now => c.now
  | .target => e.slot
  | .subject => e.owner
  | .generation => e.gen
  | .version => e.revision
  | .size => e.used
  | .deadline => e.deadline
  | .grant => e.grant
  | .holder => e.holder
  | .num n => n

inductive Check where
  | eq (a b : Word)
  | lt (a b : Word)
  | le (a b : Word)
  | both (a b : Check)
  | either (a b : Check)
  | neg (a : Check)

def Check.holds (s : Ledger.Slot) (c : Scope) (e : Evidence) : Check → Prop
  | .eq a b => a.read s c e = b.read s c e
  | .lt a b => a.read s c e < b.read s c e
  | .le a b => a.read s c e ≤ b.read s c e
  | .both a b => a.holds s c e ∧ b.holds s c e
  | .either a b => a.holds s c e ∨ b.holds s c e
  | .neg a => ¬a.holds s c e

def current : Check :=
  .both (.either (.eq .phase (.num 2)) (.eq .phase (.num 3)))
    (.both (.lt .slot (.num 2))
      (.both (.lt (.num 0) .owner)
        (.both (.lt (.num 0) .revision)
          (.both (.eq .target .slot)
            (.both (.eq .subject .owner)
              (.both (.eq .generation .gen) (.eq .version .revision)))))))

def complete : Check :=
  .both (.eq .size .used) (.both (.le .grant (.num 1)) (.le .holder (.num 2)))

def required : Check :=
  .both (.eq .grant (.num 1)) (.both (.eq .holder (.num 1)) (.lt .now .deadline))

theorem currentExact (s : Ledger.Slot) (c : Scope) (e : Evidence) :
    current.holds s c e ↔ live s ∧ bound s c e := by rfl

theorem completeExact (s : Ledger.Slot) (c : Scope) (e : Evidence) :
    complete.holds s c e ↔ known s e := by rfl

theorem requiredExact (s : Ledger.Slot) (c : Scope) (e : Evidence) :
    required.holds s c e ↔ needed c e := by rfl

def relation (s : Ledger.Slot) (c : Scope) (e : Evidence) (r : Nat) : Prop :=
  (r = 0 ∨ r = 1 ∨ r = 6 ∨ r = 7) ∧
  (r = 0 ↔ ¬current.holds s c e) ∧
  (r = 1 ↔ current.holds s c e ∧ complete.holds s c e ∧ required.holds s c e) ∧
  (r = 6 ↔ current.holds s c e ∧ complete.holds s c e ∧ ¬required.holds s c e) ∧
  (r = 7 ↔ current.holds s c e ∧ ¬complete.holds s c e)

theorem relationExact (s : Ledger.Slot) (c : Scope) (e : Evidence) (r : Nat) :
    relation s c e r ↔ r = verdict s c e := by
  simp only [relation, currentExact, completeExact, requiredExact]
  constructor
  · rintro ⟨bits, deny, keep, close, lost⟩
    obtain ⟨d, k, x, q⟩ := classified s c e
    rcases bits with h | h | h | h
    · exact h.trans (d.mpr (deny.mp h)).symm
    · exact h.trans (k.mpr (keep.mp h)).symm
    · exact h.trans (x.mpr (close.mp h)).symm
    · exact h.trans (q.mpr (lost.mp h)).symm
  · rintro rfl
    exact ⟨range s c e, classified s c e⟩

inductive Clause where
  | status
  | branch (code : Nat) (condition : Check)

def clauses : List Clause :=
  [.status, .branch 0 (.neg current),
   .branch 1 (.both current (.both complete required)),
   .branch 6 (.both current (.both complete (.neg required))),
   .branch 7 (.both current (.neg complete))]

def Clause.holds (s : Ledger.Slot) (c : Scope) (e : Evidence) (r : Nat) : Clause → Prop
  | .status => r = 0 ∨ r = 1 ∨ r = 6 ∨ r = 7
  | .branch code condition => r = code ↔ condition.holds s c e

theorem clausesExact (s : Ledger.Slot) (c : Scope) (e : Evidence) (r : Nat) :
    (∀ a ∈ clauses, a.holds s c e r) ↔ r = verdict s c e := by
  rw [← relationExact]
  simp [clauses, Clause.holds, Check.holds, relation]

theorem auditExact (s : Ledger.Slot) (c : Scope) (e : Evidence) (r : Nat)
    (h : ∀ a ∈ clauses, a.holds s c e r) :
    issue s r = result s c e ∧ (excess s c e = 4 ↔ r = 6) ∧
    (r ≠ 0 → excess (issue s r) c e = 0) := by
  rw [(clausesExact s c e r).mp h]
  exact ⟨rfl, excessExact s c e, settled s c e⟩

end Use
