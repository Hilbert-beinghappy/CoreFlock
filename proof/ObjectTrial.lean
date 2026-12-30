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
