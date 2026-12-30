import Std
namespace Receipt

structure View where
  ref : Nat
  cursor : Nat
  finish : Nat
  total : Nat
  completed : Nat
  count : Nat
  io : Nat
  live : Nat
  source : Nat
  digest : Nat

def exactRead (v : View) : Prop :=
  0 < v.ref ∧ v.completed = v.ref ∧ v.io = 1 ∧ v.live = 1 ∧ v.source = 1 ∧
  0 < v.count ∧ v.count ≤ 16384 ∧ v.cursor + v.count = v.finish ∧
  v.finish ≤ v.total ∧ v.total ≤ 2097152

def guard (v : View) : Bool :=
  v.ref != 0 && v.completed == v.ref && v.io == 1 && v.live == 1 && v.source == 1 &&
  v.cursor < v.finish && v.finish ≤ v.total && v.total ≤ 2097152 &&
  v.count ≤ 16384 && v.count == v.finish - v.cursor

def decideRead (v : View) : Nat :=
  if guard v then
    if v.finish = v.total then (if v.digest = 1 then 2 else 0)
    else (if v.digest = 0 then 1 else 0)
  else 0

theorem refinement (v : View) : guard v = true ↔ exactRead v := by
  have delta : (v.cursor < v.finish ∧ v.count = v.finish - v.cursor) ↔
      0 < v.count ∧ v.cursor + v.count = v.finish := by omega
  simp [guard,exactRead,Nat.pos_iff_ne_zero] at *
  omega

theorem ready (v : View) : decideRead v = 2 ↔
    exactRead v ∧ v.finish = v.total ∧ v.digest = 1 := by
  have := refinement v
  unfold decideRead
  split
  · split <;> split <;> simp_all
  · simp_all

theorem more (v : View) : decideRead v = 1 ↔
    exactRead v ∧ v.finish < v.total ∧ v.digest = 0 := by
  have h := refinement v
  have le : exactRead v → v.finish ≤ v.total := by
    intro ok
    unfold exactRead at ok
    omega
  unfold decideRead
  split
  · split <;> split <;> simp_all <;> omega
  · simp_all

theorem range (v : View) : decideRead v ≤ 2 := by
  unfold decideRead
  split
  · split <;> split <;> decide
  · decide

theorem success (v : View) (h : decideRead v ≠ 0) : exactRead v := by
  have lim := range v
  by_cases one : decideRead v = 1
  · exact ((more v).mp one).1
  · exact ((ready v).mp (by omega)).1

theorem reject (v : View) (h : v.ref ≠ v.completed ∨ v.ref = 0 ∨ v.live ≠ 1 ∨
    v.io ≠ 1 ∨ v.source ≠ 1 ∨ v.cursor + v.count ≠ v.finish) : decideRead v = 0 := by
  apply Classical.byContradiction
  intro accepted
  have := success v accepted
  unfold exactRead at this
  omega

theorem noEarly (v : View) (h : v.finish < v.total ∨ v.digest ≠ 1) :
    decideRead v ≠ 2 := by
  intro ok
  have := (ready v).mp ok
  omega

theorem consumed (v : View) : decideRead {v with ref := 0} = 0 :=
  reject _ (by simp)

def witness : View := ⟨1,2097151,2097152,2097152,1,1,1,1,1,1⟩
theorem finalByte : decideRead witness = 2 := by decide
theorem prefixByte : decideRead ⟨1,0,1,2,1,1,1,1,1,0⟩ = 1 := by decide
end Receipt
