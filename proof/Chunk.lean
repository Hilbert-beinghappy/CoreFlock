import Std
namespace Chunk

structure Key where
  binding : Nat
  job : Nat
  attempt : Nat
  policy : Nat
  operation : Nat
  object : Nat
  block : Nat
  version : Nat
  slot : Nat
  total : Nat
  deriving DecidableEq

structure View where
  key : Key
  cursor : Nat
  live : Nat
  received : Key
  offset : Nat
  count : Nat

def identified (k : Key) : Prop :=
  0 < k.binding ∧ 0 < k.job ∧ 0 < k.attempt ∧ 0 < k.policy ∧ 0 < k.operation ∧
  0 < k.object ∧ 0 < k.version ∧ 0 < k.slot

def legal (v : View) : Prop :=
  identified v.key ∧ v.live = 1 ∧ v.received = v.key ∧ v.offset = v.cursor ∧
  0 < v.count ∧ v.count ≤ 16384 ∧ v.offset + v.count ≤ v.key.total ∧ v.key.total ≤ 2097152

def guard (v : View) : Bool :=
  let k := v.key
  k.binding != 0 && k.job != 0 && k.attempt != 0 && k.policy != 0 &&
  k.operation != 0 && k.object != 0 && k.version != 0 && k.slot != 0 &&
  v.live == 1 && decide (v.received = k) && v.offset == v.cursor &&
  k.total ≤ 2097152 && v.cursor < k.total && v.count != 0 &&
  v.count ≤ 16384 && v.count ≤ k.total - v.cursor

def propose (v : View) := if guard v then v.cursor + v.count else 0

theorem refinement (v : View) : guard v = true ↔ legal v := by
  by_cases same : v.received = v.key
  · have bound : (v.cursor < v.key.total ∧ v.count ≠ 0 ∧ v.count ≤ 16384 ∧
        v.count ≤ v.key.total - v.cursor) ↔
        (0 < v.count ∧ v.count ≤ 16384 ∧ v.cursor + v.count ≤ v.key.total) := by omega
    by_cases pos : v.offset = v.cursor
    · simp [guard,legal,identified,same,pos,and_assoc,Nat.pos_iff_ne_zero] at *
      omega
    · simp [guard,legal,pos]
  · simp [guard,legal,same]

theorem refusal (v : View) : propose v = 0 ↔ ¬legal v := by
  unfold propose
  split
  · next h =>
      have ok := (refinement v).mp h
      have positive := ok.2.2.2.2.1
      simp [ok,Nat.ne_of_gt positive]
  · next h => simp [mt (refinement v).mpr h]

theorem admitted (v : View) (h : propose v ≠ 0) : legal v :=
  by
    apply Classical.byContradiction
    intro bad
    exact h ((refusal v).mpr bad)

theorem endpoint (v : View) (h : propose v ≠ 0) :
    v.offset = v.cursor ∧ propose v = v.offset + v.count ∧
    v.cursor < propose v ∧ propose v ≤ v.key.total ∧ v.key.total ≤ 2097152 := by
  have ok := admitted v h
  unfold propose
  rw [ite_eq_left ((refinement v).mpr ok)]
  unfold legal at ok
  omega

theorem fits (v : View) (h : propose v ≠ 0) : propose v < 4294967296 := by
  have := endpoint v h
  omega

theorem progress (v : View) (h : propose v ≠ 0) :
    v.key.total - propose v < v.key.total - v.cursor := by
  have := endpoint v h
  omega

theorem duplicate (v : View) (h : propose v ≠ 0) :
    propose {v with cursor := propose v} = 0 := by
  have := endpoint v h
  apply (refusal _).mpr
  simp only [legal]
  omega

theorem current (v : View) (h : propose v ≠ 0) :
    v.live = 1 ∧ v.received = v.key := by
  exact ⟨(admitted v h).2.1,(admitted v h).2.2.1⟩

theorem revoked (v : View) (h : v.live ≠ 1 ∨ v.received ≠ v.key) :
    propose v = 0 := by
  apply (refusal _).mpr
  intro ok
  exact h.elim (fun a => a ok.2.1) (fun a => a ok.2.2.1)

theorem contiguous (a b : View) (ha : propose a ≠ 0) (hb : propose b ≠ 0)
    (advance : b.cursor = propose a) :
    a.offset + a.count = b.offset ∧ propose b = a.cursor + a.count + b.count := by
  have := endpoint a ha
  have := endpoint b hb
  omega

def witness : View :=
  let k : Key := ⟨6,11,3,7,1,1,0,1,1,2097152⟩
  ⟨k,0,1,k,0,16384⟩

theorem first : propose witness = 16384 := by decide
theorem last : propose {witness with cursor := 2097151,offset := 2097151,count := 1} = 2097152 := by decide
end Chunk
