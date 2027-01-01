import Visit
import Progress
import Preflight
import Trial
import Touch
import Mapping

namespace Guest

def order (fail cancel : Nat) : Nat → Nat → List Nat
  | 0, _ => []
  | fuel+1, a =>
    if a = 0 then [] else a :: order fail cancel fuel
      (Trial.advance a (if fail = a then 1 else 0) (if cancel = a then 1 else 0))

def path (f c : Nat) := (order f c 7 1).foldl (fun n a => 10*n+a) 0

theorem success : path 0 0 = 1234567 := by decide
theorem cancel : path 0 4 = 123467 := by decide
theorem lock : path 4 0 = 12347 := by decide
theorem observe : path 5 0 = 1234567 := by decide
theorem earlier : path 1 0 = 1 ∧ path 2 0 = 127 ∧ path 3 0 = 1237 := by decide
theorem later : path 6 0 = 1234567 ∧ path 7 0 = 1234567 := by decide
theorem cap : 200704*4096 = Preflight.pinned ∧ Preflight.pinned + 112*1048576 +
    Preflight.reserve = Preflight.cap := by decide
theorem marker : Touch.allowed 4096 165 ∧ Touch.allowed 200704 90 := by decide
theorem policy : Preflight.localOK {process := 50331649} = false ∧
    Preflight.localOK {swap := 1} = false := ⟨Preflight.helperOver, Preflight.swapOn⟩
theorem short (s : Mapping.Sample) (h : s .locked + 4096 = s .need) :
    Mapping.verdict s = 0 := by
  by_cases a : Mapping.verdict s = 0
  · exact a
  · have := Mapping.bytes s a
    omega
theorem split (s : Mapping.Sample) (h : s .count ≠ 1) : Mapping.verdict s = 0 := by
  by_cases a : Mapping.verdict s = 0
  · exact a
  · have := Mapping.matching s a
    omega
theorem backed (s : Mapping.Sample) (h : s .file > 0) : Mapping.verdict s = 0 := by
  by_cases a : Mapping.verdict s = 0
  · exact a
  · have := Mapping.bytes s a
    omega
theorem kinds : Mapping.verdict (Mapping.sample 0 16777216) = 1 ∧
    Mapping.verdict (Mapping.sample 1 Preflight.pinned) = 2 :=
  ⟨Mapping.diagnostic, Mapping.production⟩
end Guest

namespace Single
def fits (stable scratch need : Nat) : Bool :=
  decide (stable = 805306368 ∧ scratch = 16777216 ∧ 0 < need ∧ need ≤ stable)
theorem bounded (s t b : Nat) (h : fits s t b = true) :
    b + t ≤ 822083584 ∧ b ≤ 805306368 := by
  simp [fits] at h
  omega
theorem neverFull (s t : Nat) : fits s t 1610612736 = false := by
  simp [fits]
  omega
theorem small : fits 805306368 16777216 16777216 = true := by decide
theorem noScratch : fits 805306368 16777216 805306369 = false := by decide
end Single

namespace Single
def marker (i : Nat) := i % 256
theorem inversion (i : Nat) : marker i ≤ 255 ∧ 255 - marker i ≤ 255 ∧
    255 - (255 - marker i) = marker i ∧ marker i ≠ 255 - marker i := by
  unfold marker
  omega
theorem index (i : Nat) (h : i < 16777216) : i+1 ≤ 16777216 := by omega
end Single

namespace Entropy
def block := 2097152
def cursor (done got : Nat) : Nat :=
  if 0 < got ∧ done + got ≤ block then done + got else 0

theorem progress (d g : Nat) : cursor d g ≠ 0 ↔ 0 < g ∧ d + g ≤ block := by
  unfold cursor
  split <;> omega

theorem exact (d g : Nat) (ok : cursor d g ≠ 0) :
    d < cursor d g ∧ cursor d g = d+g ∧ cursor d g ≤ block := by
  unfold cursor at *
  split at ok <;> simp_all <;> omega

theorem extent (i j : Nat) (a : i < 8) (b : j < block) :
    i * block + j < 16777216 ∧ i * 64 + 63 < 512 := by
  unfold block at *
  omega

theorem disjoint (i j : Nat) (h : i < j) :
    i*block + block ≤ j*block ∧ i*64 + 64 ≤ j*64 := by
  unfold block
  omega

theorem restore (xs : List Nat) (h : ∀ x ∈ xs, x ≤ 255) :
    (xs.map (fun x => 255-x)).map (fun x => 255-x) = xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.mem_cons, forall_eq_or_imp] at h
    simp only [List.map_cons, ih h.2, Nat.sub_sub_self h.1]

def advance (phase matched : Nat) : Nat :=
  if 0 < phase ∧ phase ≤ 16 ∧ matched = 1 then phase + 1 else 0

theorem finish (p m : Nat) : advance p m = 17 ↔ p = 16 ∧ m = 1 := by
  unfold advance
  split <;> omega

theorem failed (p m n : Nat) (bad : m ≠ 1) :
    advance (advance p m) n = 0 := by simp [advance,bad]

theorem manifest (n : Nat) (h : n = 384 ∨ n = 1536) :
    2*n*64 = (if n = 384 then 49152 else 196608) := by
  rcases h with rfl | rfl <;> decide
end Entropy

namespace StableReadback
def step (count phase matched : Nat) : Nat :=
  if (count = 8 ∨ count = 384) ∧ 0 < phase ∧ phase ≤ 2*count ∧ matched = 1
  then phase+1 else 0

theorem diagnostic (p m : Nat) : step 8 p m = Entropy.advance p m := by
  simp [step,Entropy.advance]

theorem complete (p m : Nat) : step 384 p m = 769 ↔ p = 768 ∧ m = 1 := by
  unfold step
  split <;> omega

theorem failed (n p m k : Nat) (bad : m ≠ 1) :
    step n (step n p m) k = 0 := by simp [step,bad]

theorem extent (i j : Nat) (a : i < 384) (b : j < Entropy.block) :
    i*Entropy.block+j < 805306368 ∧ i*64+63 < 24576 := by
  unfold Entropy.block at *
  omega

theorem scratch (i j : Nat) (a : i < 384) (b : j < Entropy.block) :
    i*Entropy.block+j < 384*Entropy.block ∧
    384*Entropy.block + 8*Entropy.block = Preflight.pinned := by
  have h := extent i j a b
  exact ⟨h.1,by decide⟩

theorem phase (n i pass : Nat) (hn : n = 8 ∨ n = 384) (hi : i < n) (hp : pass < 2) :
    step n (pass*n+i+1) 1 = pass*n+i+2 := by
  rcases hn with rfl | rfl <;> unfold step <;> split <;> omega
end StableReadback

namespace FreshTenant
def accept (previous current observed checked : Nat) : Nat :=
  if 0 < previous ∧ previous < current ∧ observed = current ∧ checked = Preflight.pinned
  then 1 else 0

theorem exact (p c o n : Nat) : accept p c o n = 1 ↔
    0 < p ∧ p < c ∧ o = c ∧ n = Preflight.pinned := by simp [accept]

theorem replay (p c n : Nat) : accept p c p n = 0 := by
  unfold accept
  split <;> omega

theorem short (p c o n : Nat) (h : n < Preflight.pinned) : accept p c o n = 0 := by
  unfold accept
  split <;> omega

theorem fresh (p c : Nat) (h : 0 < p) (k : p < c) :
    accept p c c Preflight.pinned = 1 := by simp [accept,h,k]

theorem range (i : Nat) (h : i < Preflight.pinned) :
    i + 1 ≤ 822083584 ∧ i / 4096 < 200704 := by
  have size : Preflight.pinned = 822083584 := by decide
  rw [size] at h
  omega
end FreshTenant

namespace SlotRoute
def localSlot (i : Nat) := (77 * (766 - i)) % 384
def remoteSlot (i : Nat) := (5 * ((7*i + 3) % 384) + 1) % 384

theorem localInverse (i : Nat) (hi : i < 384) :
    Visit.block 384 1 1 (localSlot i) = Visit.block 384 2 0 i := by
  have bound : localSlot i < 384 := Nat.mod_lt _ (by decide)
  simp [Visit.block,Visit.supported,bound,hi]
  unfold localSlot
  omega

theorem remoteForward (i : Nat) (hi : i < 384) :
    Visit.block 384 1 1 (Visit.block 384 2 1 i) = 384 + remoteSlot i := by
  have bound : (7*i+3)%384 < 384 := Nat.mod_lt _ (by decide)
  simp [Visit.block,Visit.supported,bound,hi,remoteSlot]

theorem localUnique (i j : Nat) (a : i < 384) (b : j < 384)
    (h : localSlot i = localSlot j) : i = j := by
  apply Visit.localUnique 384 i j (Or.inl rfl) a b
  rw [← localInverse i a,← localInverse j b,h]

theorem remoteUnique (i j : Nat) (a : i < 384) (b : j < 384)
    (h : remoteSlot i = remoteSlot j) : i = j := by
  have ok : Visit.supported 384 := Or.inl rfl
  apply Visit.secondUnique 384 i j ok a b
  apply Visit.firstUnique 384 _ _ ok (Visit.halves 384 i ok a).2.2.2.2.2
    (Visit.halves 384 j ok b).2.2.2.2.2
  rw [remoteForward i a,remoteForward j b,h]

theorem bounds (i : Nat) : localSlot i < 384 ∧ remoteSlot i < 384 :=
  ⟨Nat.mod_lt _ (by decide),Nat.mod_lt _ (by decide)⟩
end SlotRoute

namespace StreamManifest
def complete (cursor id verified cleared : Nat) : Nat :=
  if 384 ≤ cursor ∧ cursor < 768 ∧ id = cursor ∧ verified = 1 ∧ cleared = 1
  then cursor + 1 else 0

theorem accepted (c i v z : Nat) : complete c i v z ≠ 0 ↔
    384 ≤ c ∧ c < 768 ∧ i = c ∧ v = 1 ∧ z = 1 := by
  unfold complete
  split <;> omega

theorem sticky (i v z : Nat) : complete 0 i v z = 0 := by simp [complete]

theorem terminal (c i v z : Nat) : complete c i v z = 768 ↔
    c = 767 ∧ i = 767 ∧ v = 1 ∧ z = 1 := by
  unfold complete
  split <;> omega

theorem layout (i j : Nat) (hi : 384 ≤ i) (h : i < 768) (hj : j < Entropy.block) :
    24576 ≤ i*64 ∧ i*64+63 < 49152 ∧
    805306368 ≤ 384*Entropy.block+j ∧ 384*Entropy.block+j < 807403520 ∧
    807403520+7*Entropy.block = Preflight.pinned := by
  have size : Preflight.pinned = 822083584 := by decide
  unfold Entropy.block at *
  omega
end StreamManifest

namespace DirectoryReplay
open Progress

theorem reads (a : Nat) (events : List Record)
    (h : events.foldl (step 384 a) 1 = 1537) : events.length = 1536 := by
  have done := prefixCount 384 a events (by omega)
  omega

theorem accepted (a c : Nat) (e : Record) (h : step 384 a c e ≠ 0) :
    e = expected 384 a c ∧ e.seq = c ∧ e.verified = 1 ∧ c ≤ 1536 := by
  have x := (exact 384 a c e).mp h
  have y := advance 384 a c e h
  exact ⟨x.2.2.2.2,y.2.2.1,y.2.2.2,x.2.2.2.1⟩

theorem changed (a c : Nat) (e bad : Record) (h : step 384 a c e ≠ 0) (k : bad ≠ e) :
    step 384 a c bad = 0 := by
  apply Classical.byContradiction
  intro ok
  exact k ((accepted a c bad ok).1.trans (accepted a c e h).1.symm)

theorem phases (pass side i : Nat) (p : pass = 1 ∨ pass = 2)
    (s : side = 0 ∨ side = 1) (hi : i < 384) :
    let c := ((pass-1)*2+side)*384+i+1
    (expected 384 1 c).id = Visit.block 384 pass side i ∧
    (expected 384 1 c).input = pass := by
  dsimp only
  have a : (((pass-1)*2+side)*384+i+1-1)/384 = (pass-1)*2+side := by omega
  have b : (((pass-1)*2+side)*384+i+1-1)%384 = i := by omega
  unfold expected
  simp only [a,b]
  rcases p with rfl | rfl <;> rcases s with rfl | rfl <;> exact ⟨rfl,rfl⟩
end DirectoryReplay

namespace Reclaim

-- Stop, last payload access, erase, unlock, unmap, independent write and readback.
def accept (stop last erased unlocked removed written checked bytes : Nat) : Prop :=
  stop ≤ last ∧ last ≤ erased ∧ erased ≤ unlocked ∧ unlocked ≤ removed ∧
  removed ≤ written ∧ written ≤ checked ∧ bytes = 16777216

theorem release (a b c d e f g n : Nat) (h : accept a b c d e f g n) :
    a ≤ e ∧ c ≤ e ∧ e ≤ f ∧ f ≤ g ∧ n = 16777216 := by
  unfold accept at h
  omega

theorem short (a b c d e f g n : Nat) (h : n < 16777216) :
    ¬ accept a b c d e f g n := by
  unfold accept
  omega

theorem elapsed (a b c d e f g n : Nat) (h : accept a b c d e f g n) :
    (b-a)+(c-b)+(d-c)+(e-d)+(f-e) = f-a ∧ f-a ≤ g-a := by
  unfold accept at h
  omega
end Reclaim

namespace Reloan

def accept (reason prior current observed refs locked scanned : Nat) : Prop :=
  reason < 3 ∧ 0 < prior ∧ prior < current ∧ observed = current ∧
  refs = 0 ∧ locked = 0 ∧ scanned = 16777216

theorem stale (r p c a b n : Nat) : ¬ accept r p c p a b n := by
  unfold accept
  omega

theorem drained (r p c o a b n : Nat) (h : accept r p c o a b n) :
    a+b = 0 ∧ n = 8 * 2097152 ∧ c > p ∧ o = c := by
  unfold accept at h
  omega

theorem live (r p c : Nat) (hr : r < 3) (hp : 0 < p) (hc : p < c) :
    accept r p c c 0 0 16777216 := by
  unfold accept
  omega
end Reloan

namespace PoolBudget
def pinned (k : Nat) := k * 822083584
def cap (k : Nat) := k * 1073741824
def fits (k memory combined ancestor swap soft hard prior extra io control process grouped : Nat) : Prop :=
  (k = 1 ∨ k = 4) ∧ memory = cap k ∧ combined = memory ∧ ancestor ≥ memory ∧ swap = 0 ∧
  soft ≤ hard ∧ pinned k + prior + extra ≤ soft ∧ extra ≤ io ∧ io ≤ k*33554432 ∧
  control ≤ k*33554432 ∧ process ≤ k*50331648 ∧ grouped = 1

theorem reserve (k m c a w s h p x i d r g : Nat) (ok : fits k m c a w s h p x i d r g) :
    pinned k + i + d + r + k*134217728 ≤ m := by
  unfold fits cap at ok
  unfold pinned
  omega

theorem lock (k m c a w s h p x i d r g : Nat) (ok : fits k m c a w s h p x i d r g) :
    p ≤ s ∧ x ≤ s-p ∧ pinned k ≤ s-p-x ∧ s ≤ h := by
  unfold fits at ok
  omega

theorem small (l : Preflight.Limits) :
    fits 1 l.memory l.combined l.ancestor l.swap l.soft l.hard l.prior l.extra l.io
      l.directory l.process l.grouped.toNat ↔ Preflight.localOK l = true := by
  simp only [Preflight.localOK, Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq]
  cases l.grouped <;>
    simp [fits, Bool.toNat, pinned, cap, Preflight.cap, Preflight.pinned,
      Preflight.stable, Preflight.exchange, Preflight.slot, Preflight.transport, Preflight.control,
      Preflight.other] <;> omega

theorem large :
    pinned 4 = (1536+32)*2097152 ∧ cap 4 = 4294967296 ∧
    2*1536*2097152 = 6442450944 ∧ 1536*2097152 < cap 4 := by decide
end PoolBudget

namespace Capacity
open Mapping.Field

def accept (s : Mapping.Sample) (k : Nat) :=
  (k = 1 ∨ k = 4) ∧ (Mapping.checks k (PoolBudget.pinned k)).all (Mapping.test s) = true

theorem exact (s : Mapping.Sample) (k : Nat) :
    accept s k ↔ (k = 1 ∨ k = 4) ∧ Mapping.valid s k (k*822083584) := by
  rw [accept,Mapping.refinement,PoolBudget.pinned]

theorem missing (s : Mapping.Sample) (k : Nat)
    (h : s locked < k*822083584 ∨ s rss < k*822083584 ∨ 0 < s swap ∨ s count ≠ 1) :
    ¬ accept s k := by
  rw [exact]
  unfold Mapping.valid
  omega

theorem m2 (s : Mapping.Sample) : accept s 1 ↔ Mapping.verdict s = 2 := by
  rw [exact,Mapping.exactPool]
  simp

def fits (k n : Nat) := (k = 1 ∨ k = 4) ∧ 0 < n ∧ n ≤ k*805306368

theorem single (k : Nat) (h : k = 1 ∨ k = 4) :
    fits k 16777216 ∧ fits k (k*805306368) ∧ ¬ fits k (k*1610612736) := by
  unfold fits
  omega

theorem slice (i : Nat) (h : i < 4) :
    i*822083584 + 200704*4096 ≤ 3288334336 ∧
    i*822083584 + 200704*4096 = (i+1)*822083584 := by omega

theorem reborrow (p c seen scanned : Nat)
    (ok : p > 0 ∧ c > p ∧ seen = c ∧ scanned = 3288334336) :
    seen ≠ p ∧ scanned = 802816*4096 := by omega
end Capacity

namespace LargeSlotRoute
def localSlot (i : Nat) := (1229 * (3070 - i)) % 1536
def remoteSlot (i : Nat) := (5 * ((7*i + 3) % 1536) + 1) % 1536

theorem localInverse (i : Nat) (hi : i < 1536) :
    Visit.block 1536 1 1 (localSlot i) = Visit.block 1536 2 0 i := by
  have bound : localSlot i < 1536 := Nat.mod_lt _ (by decide)
  simp [Visit.block,Visit.supported,bound,hi]
  unfold localSlot
  omega

theorem remoteForward (i : Nat) (hi : i < 1536) :
    Visit.block 1536 1 1 (Visit.block 1536 2 1 i) = 1536 + remoteSlot i := by
  have bound : (7*i+3)%1536 < 1536 := Nat.mod_lt _ (by decide)
  simp [Visit.block,Visit.supported,bound,hi,remoteSlot]

theorem localUnique (i j : Nat) (a : i < 1536) (b : j < 1536)
    (h : localSlot i = localSlot j) : i = j := by
  apply Visit.localUnique 1536 i j (Or.inr rfl) a b
  rw [← localInverse i a,← localInverse j b,h]

theorem remoteUnique (i j : Nat) (a : i < 1536) (b : j < 1536)
    (h : remoteSlot i = remoteSlot j) : i = j := by
  have ok : Visit.supported 1536 := Or.inr rfl
  apply Visit.secondUnique 1536 i j ok a b
  apply Visit.firstUnique 1536 _ _ ok (Visit.halves 1536 i ok a).2.2.2.2.2
    (Visit.halves 1536 j ok b).2.2.2.2.2
  rw [remoteForward i a,remoteForward j b,h]

theorem bounds (i : Nat) : localSlot i < 1536 ∧ remoteSlot i < 1536 :=
  ⟨Nat.mod_lt _ (by decide),Nat.mod_lt _ (by decide)⟩
end LargeSlotRoute

namespace LargeDirectoryReplay
open Progress

theorem reads (a : Nat) (events : List Record)
    (h : events.foldl (step 1536 a) 1 = 6145) : events.length = 6144 := by
  have done := prefixCount 1536 a events (by omega)
  omega

theorem accepted (a c : Nat) (e : Record) (h : step 1536 a c e ≠ 0) :
    e = expected 1536 a c ∧ e.seq = c ∧ e.verified = 1 ∧ c ≤ 6144 := by
  have x := (exact 1536 a c e).mp h
  have y := advance 1536 a c e h
  exact ⟨x.2.2.2.2,y.2.2.1,y.2.2.2,x.2.2.2.1⟩

theorem changed (a c : Nat) (e bad : Record) (h : step 1536 a c e ≠ 0) (k : bad ≠ e) :
    step 1536 a c bad = 0 := by
  apply Classical.byContradiction
  intro ok
  exact k ((accepted a c bad ok).1.trans (accepted a c e h).1.symm)

theorem phases (pass side i : Nat) (p : pass = 1 ∨ pass = 2)
    (s : side = 0 ∨ side = 1) (hi : i < 1536) :
    let c := ((pass-1)*2+side)*1536+i+1
    (expected 1536 1 c).id = Visit.block 1536 pass side i ∧
    (expected 1536 1 c).input = pass := by
  dsimp only
  have a : (((pass-1)*2+side)*1536+i+1-1)/1536 = (pass-1)*2+side := by omega
  have b : (((pass-1)*2+side)*1536+i+1-1)%1536 = i := by omega
  unfold expected
  simp only [a,b]
  rcases p with rfl | rfl <;> rcases s with rfl | rfl <;> exact ⟨rfl,rfl⟩
end LargeDirectoryReplay

namespace FullReclaim

def result (stop last erased unlocked removed written checked bytes : Nat) :=
  if stop ≤ last ∧ last ≤ erased ∧ erased ≤ unlocked ∧ unlocked ≤ removed ∧
     removed ≤ written ∧ written ≤ checked ∧ bytes = 3221225472 then
    if written - stop ≤ 5000000000 then 1 else 2
  else 0

theorem delivered (a b c d e f g n : Nat) :
    result a b c d e f g n = 1 ↔
    a ≤ b ∧ b ≤ c ∧ c ≤ d ∧ d ≤ e ∧ e ≤ f ∧ f ≤ g ∧ n = 786432*4096 ∧
    f ≤ a + 5000000000 := by
  unfold result
  repeat' split
  all_goals omega

theorem late (a b c d e f g n : Nat) (h : result a b c d e f g n = 2) :
    f > a + 5000000000 ∧ n = 3221225472 := by
  unfold result at h
  split at h
  · split at h <;> omega
  · contradiction

theorem noOverlap (a b c d e f g n : Nat) (h : result a b c d e f g n ≠ 0) :
    a ≤ d ∧ d ≤ e ∧ e ≤ f ∧ f ≤ g ∧ n = 3221225472 := by
  unfold result at h
  split at h <;> omega

theorem slices (i : Nat) (h : i < 786432) :
    i*4096 + 4096 ≤ 3221225472 ∧ i*4096 + 4096 ≤ 3288334336 := by omega

end FullReclaim
