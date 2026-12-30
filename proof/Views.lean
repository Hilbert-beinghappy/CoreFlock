import Bytes
namespace Views
open Bytes

structure Block where
  slot : Nat
  gen : Nat
  ver : Nat := 0
  a : Nat := 0
  b : Nat := 0
  data : Payload := zero
  deriving Inhabited, DecidableEq

structure Window where
  mode : Nat := 0
  id : Nat := 0
  off : Nat := 0
  len : Nat := 0
  done : Nat := 0
  data : Payload := zero
  deriving DecidableEq

structure State where
  last : Nat
  live : Bool
  left : Nat := 2
  right : Nat := 5
  blocks : List Block
  w : Window := {}
  deriving DecidableEq

structure Event where
  op : Nat
  id : Nat
  off : Nat
  len : Nat
  slot : Nat
  gen : Nat
  ver : Nat
  data : Nat

structure Result where
  s : State
  reason : Nat := 0
  k : Nat := 0
  done : Nat := 0
  read : Nat := 0

def fresh (last g : Nat) : State :=
  {last, live := g != 0, blocks := [0,1,3,4].map fun x => {slot := x, gen := g}}

def width (o l : Nat) := min l (4 - o%4)
def readBytes (p : Payload) (i : Nat) : Nat → Nat
  | 0 => 0
  | n+1 => getByte p i + 256 * readBytes p (i+1) n

def patch (p : Payload) (i v : Nat) : Nat → Payload
  | 0 => p
  | n+1 => patch (putByte p i (v%256)) (i+1) (v/256) n

def held (b : Block) := b.a != 0 || b.b != 0
def writing (w : Window) (j : Nat) := w.mode == 1 && w.off/4 == j
def busy (s : State) (j : Nat) := held s.blocks[j]! || writing s.w j

def reject (s : State) (e : Event) (n : Nat) : Result :=
  {s, reason := n, done := if e.id = s.w.id then s.w.done else 0}

def matchesWindow (w : Window) (e : Event) :=
  w.id == e.id && w.off == e.off && w.len == e.len

def matchesBlock (b : Block) (e : Event) :=
  b.slot == e.slot && b.gen == e.gen && b.ver == e.ver

def prepare (s : State) (e : Event) (b : Block) : Result :=
  let k := width e.off e.len
  if s.w.mode = 1 then reject s e 4
  else if (if s.w.mode = 2 then !matchesWindow s.w e else e.id ≤ s.last) then reject s e 2
  else if held b then reject s e 4
  else if b.ver = 0 ∧ k ≠ 4 then reject s e 3
  else if e.data ≥ 256^k ∨ b.ver ≥ 4294967295 then reject s e 7
  else
    let w : Window := ⟨1,e.id,e.off,e.len,s.w.done,patch b.data (e.off%4) e.data k⟩
    {s := {s with last := max s.last e.id, w}, k, done := w.done}

def publish (s : State) (e : Event) (b : Block) : Result :=
  let j := e.off/4
  let k := width e.off e.len
  let d := s.w.done + k
  let next : Window := if k < e.len then ⟨2,e.id,e.off+k,e.len-k,d,zero⟩ else {}
  let slot := if j < 2 then s.left else s.right
  let u : Block := {slot, gen := e.id, ver := b.ver+1, data := s.w.data}
  let t := {s with blocks := s.blocks.set j u, w := next}
  {s := if j < 2 then {t with left := b.slot} else {t with right := b.slot}, k, done := d}

def accessBlock (s : State) (e : Event) (b : Block) : Result :=
  let j := e.off/4
  let k := width e.off e.len
  let update := fun u => {s with blocks := s.blocks.set j u}
  if !matchesBlock b e then reject s e 2
  else if e.op = 0 then
    if e.data ≠ 0 then reject s e 7
    else if e.id ≤ s.last then reject s e 2
    else if b.ver = 0 then reject s e 3
    else if writing s.w j ∨ (b.a ≠ 0 ∧ b.b ≠ 0) then reject s e 4
    else
      let u := if b.a = 0 then {b with a := e.id} else {b with b := e.id}
      {s := {update u with last := e.id}, k, read := readBytes b.data (e.off%4) k}
  else if e.op = 1 then
    if e.off%4 ≠ 0 ∨ e.len ≠ 4 ∨ e.data ≠ 0 then reject s e 7
    else if e.id = 0 then reject s e 2
    else if e.id = b.a then {s := update {b with a := 0}}
    else if e.id = b.b then {s := update {b with b := 0}}
    else reject s e 2
  else if e.op = 2 then prepare s e b
  else if e.op = 3 then
    if s.w.mode ≠ 1 ∨ !matchesWindow s.w e then reject s e 2
    else if e.data ≠ readBytes s.w.data 0 4 then reject s e 6
    else publish s e b
  else if e.op = 4 then
    if e.data ≠ 0 then reject s e 7
    else if s.w.mode = 0 ∨ !matchesWindow s.w e then reject s e 2
    else {s := {s with w := {}}, done := s.w.done}
  else if e.op = 5 then
    if j < 2 ∨ e.id ≠ 0 ∨ e.data ≠ 0 then reject s e 7
    else if b.ver = 0 then reject s e 3
    else reject s e (if busy s 0 && busy s 1 then 4 else 5)
  else reject s e 7

def step (s : State) (e : Event) : Result :=
  if e.op = 6 ∨ e.op = 7 then
    if e.off+e.len+e.slot+e.gen+e.ver+e.data ≠ 0 then reject s e 7
    else if e.id ≤ s.last ∨ s.live != (e.op == 6) then reject s e 2
    else if s.w.mode ≠ 0 ∨ s.blocks.any held then reject s e 4
    else {s := fresh e.id (if e.op = 6 then 0 else e.id)}
  else if !s.live then reject s e 8
  else if e.off > 16 ∨ e.len > 16-e.off then reject s e 1
  else if e.len = 0 then
    if (e.op = 0 ∨ e.op = 2) ∧ e.id+e.slot+e.gen+e.ver+e.data = 0 then {s}
    else reject s e 7
  else accessBlock s e s.blocks[e.off/4]!

def bill (live taken : Bool) : List Nat :=
  if !live then [12,0,0] else if taken then [0,4,8] else [4,0,8]

def report (r : Result) : List Nat :=
  let s := r.s
  let w := s.w
  [r.reason,r.k,r.done,r.read,s.last,s.live.toNat,s.left] ++
  bill s.live (w.mode == 1 && w.off < 8) ++ [s.right] ++
  bill s.live (w.mode == 1 && w.off ≥ 8) ++
  s.blocks.flatMap (fun b => [b.slot,b.gen,b.ver,b.a,b.b,readBytes b.data 0 4]) ++
  [w.mode,w.id,w.off,w.len,w.done,readBytes w.data 0 4]

theorem conserved (l t : Bool) : (bill l t).sum = 12 := by cases l <;> cases t <;> rfl

theorem bounded (o l : Nat) : width o l ≤ l ∧ o%4 + width o l ≤ 4 := by
  unfold width
  omega

theorem progress (o l : Nat) (h : 0 < l) : 0 < width o l := by
  unfold width
  omega

theorem splitExact (o l : Nat) : width o l + (l - width o l) = l := by
  have := bounded o l
  omega

theorem nextBlock (o l : Nat) (h : width o l < l) : (o + width o l)%4 = 0 := by
  unfold width at *
  omega

theorem within (o l : Nat) (h : l > 0) (a : o ≤ 16) (b : l ≤ 16-o) :
    o/4 < 4 ∧ o+width o l ≤ 16 := by
  have := bounded o l
  omega

theorem unchanged (s : State) (e : Event) (n : Nat) :
    (reject s e n).s = s ∧ (reject s e n).read = 0 := by exact ⟨rfl,rfl⟩

theorem stagePrivate (s : State) (e : Event) (b : Block) :
    (prepare s e b).s.blocks = s.blocks := by
  unfold prepare
  dsimp only
  (repeat' split) <;> rfl

theorem noConflict (s : State) (e : Event) (b : Block) (h : held b = true) :
    (prepare s e b).s = s := by
  simp [prepare,h,reject]
  (repeat' split) <;> rfl

theorem exclusive (s : State) (e : Event) (b : Block) (h : s.w.mode = 1) :
    prepare s e b = reject s e 4 := by simp [prepare,h]

theorem stale (s : State) (e : Event) (b : Block) (h : e.gen ≠ b.gen) :
    accessBlock s e b = reject s e 2 := by
  simp [accessBlock,matchesBlock,Ne.symm h]

theorem patchGood (n i v : Nat) (p : Payload) (h : good p) :
    good (patch p i v n) := by
  induction n generalizing i v p with
  | zero => exact h
  | succ n ih => exact ih _ _ _ (writeWidth _ _ _ h (by omega))

theorem outside (n i j v : Nat) (p : Payload) (hj : j < 4) (h : j < i ∨ i+n ≤ j) :
    getByte (patch p i v n) j = getByte p j := by
  induction n generalizing i v p with
  | zero => rfl
  | succ n ih =>
    rw [patch, ih _ _ _ (by omega), writeFrame _ _ _ _ hj (by omega)]

end Views
