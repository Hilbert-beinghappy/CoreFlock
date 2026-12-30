import Chunk
import Receipt
namespace ObjectTrial

def width (total cursor : Nat) := min 16384 (total - cursor)
def receipt (v : Chunk.View) (observed source live digest : Nat) : Receipt.View :=
  ⟨v.key.operation,v.cursor,Chunk.propose v,v.key.total,v.key.operation,
    observed,1,live,source,digest⟩

def result (v : Chunk.View) (observed source live digest : Nat) :=
  Receipt.decideRead (receipt v observed source live digest)

theorem progress (n i : Nat) (h : i < n) :
    i < i + width n i ∧ i + width n i ≤ n ∧ width n i ≤ 16384 := by
  unfold width
  omega

theorem linked (v : Chunk.View) (o s l d : Nat) (h : result v o s l d ≠ 0) :
    Chunk.legal v ∧ o = v.count ∧ v.cursor + o = Chunk.propose v ∧ s = 1 ∧ l = 1 := by
  have a := Receipt.success _ h
  simp only [Receipt.exactRead,receipt] at a
  have b : Chunk.propose v ≠ 0 := by omega
  have e := Chunk.endpoint v b
  exact ⟨Chunk.admitted v b,by omega,by omega,by omega,by omega⟩

theorem ready (v : Chunk.View) (o s l d : Nat) (h : result v o s l d = 2) :
    v.cursor + o = v.key.total ∧ d = 1 ∧ v.received = v.key := by
  have a := (Receipt.ready _).mp h
  have b := linked v o s l d (by omega)
  simp only [receipt] at a
  exact ⟨by omega,a.2.2,b.1.2.2.1⟩

theorem stale (v : Chunk.View) (o s l d : Nat) (bad : v.received ≠ v.key) :
    result v o s l d = 0 := by
  apply Classical.byContradiction
  intro h
  exact bad (linked _ _ _ _ _ h).1.2.2.1

def row (total pos : Nat) :=
  let k := {Chunk.witness.key with total := total}
  let n := width total pos
  result ⟨k,pos,1,k,pos,n⟩ n 1 1 (if pos+n = total then 1 else 0)

theorem boundaries : [8192,65536,262144,2097152].map (fun n => row n 0) = [2,1,1,1] := by decide
theorem lastByte : row 2097152 2097151 = 2 := by decide
end ObjectTrial

namespace Sustained

def operation (round sender index : Nat) := 129 + 64*round + 32*(sender-1) + index

theorem bounds (r s i : Nat) (a : r < 3) (b : s = 1 ∨ s = 2) (c : i < 32) :
    129 ≤ operation r s i ∧ operation r s i ≤ 320 := by
  unfold operation
  omega

theorem unique (r s i u t j : Nat) (b : s = 1 ∨ s = 2)
    (c : i < 32) (d : t = 1 ∨ t = 2) (e : j < 32)
    (h : operation r s i = operation u t j) : r = u ∧ s = t ∧ i = j := by
  unfold operation at h
  omega

def schedule (mode sender : Nat) : Bool :=
  (sender == 1 || sender == 2) && (mode == sender || mode == 3)

theorem both (m : Nat) : (schedule m 1 && schedule m 2) = true ↔ m = 3 := by
  simp [schedule]
  omega

theorem accounting : 32*2097152 = 67108864 ∧ 32*128*48 = 196608 ∧
    3*4*32*2097152 = 805306368 := by decide
end Sustained

namespace SwapTrial

/-- PREPARE, RESERVED, both receipts, COMMIT, COMMITTED, SETTLE, ERASED. -/
def advance (phase event pairId incoming live evidence : Nat) :=
  if phase < 7 ∧ event = phase + 1 ∧ 1 ≤ pairId ∧ pairId ≤ 96 ∧
      incoming = pairId ∧ live = 1 ∧ evidence = 1 then event else 0

theorem admitted (p e i j l v : Nat) (h : advance p e i j l v ≠ 0) :
    advance p e i j l v = p + 1 ∧ p < 7 ∧ e = p + 1 ∧ 1 ≤ i ∧ i ≤ 96 ∧
    j = i ∧ l = 1 ∧ v = 1 := by
  unfold advance at *
  split at h
  · rename_i a
    rw [ite_eq_left a]
    omega
  · contradiction

theorem release (p e i j l v : Nat) (h : advance p e i j l v = 7) :
    p = 6 ∧ e = 7 ∧ i = j ∧ l = 1 ∧ v = 1 := by
  have a := admitted p e i j l v (by omega)
  omega

def slot (commits : Nat) := commits % 2
theorem alternate (n : Nat) : slot (n+1) = 1 - slot n ∧ slot (n+2) = slot n := by
  unfold slot
  omega

def operation (pairId sender : Nat) := 320 + 2 * (pairId - 1) + sender
theorem distinct (i j s t : Nat) (a : 1 ≤ i) (b : 1 ≤ j)
    (c : s = 1 ∨ s = 2) (d : t = 1 ∨ t = 2)
    (h : operation i s = operation j t) : i = j ∧ s = t := by
  unfold operation at h
  omega

theorem path : (List.range 7).map (fun p => advance p (p+1) 96 96 1 1)
    = [1,2,3,4,5,6,7] := by decide

def source (n role : Nat) := if slot n = 0 then role else 3-role

theorem identity (n role : Nat) (h : role = 1 ∨ role = 2) :
    source (n+1) role = source n (3-role) ∧ source n role ≠ source n (3-role) := by
  unfold source slot
  split <;> split <;> omega

theorem publish (p e i j l v : Nat) (h : advance p e i j l v = 5) :
    p = 4 ∧ e = 5 ∧ i = j ∧ l = 1 ∧ v = 1 := by
  have a := admitted p e i j l v (by omega)
  omega

theorem control : 3 * 16 * 96 = 4608 ∧ 96 * 2097152 = 201326592 := by decide
end SwapTrial
