import Std
namespace Octets

structure Bytes where
  a : Nat
  b : Nat
  c : Nat
  d : Nat
  deriving DecidableEq

def valid (v : Bytes) := v.a < 256 ∧ v.b < 256 ∧ v.c < 256 ∧ v.d < 256
def encode (n : Nat) : Bytes :=
  ⟨n / 16777216, n / 65536 % 256, n / 256 % 256, n % 256⟩
def decode (v : Bytes) := v.a * 16777216 + v.b * 65536 + v.c * 256 + v.d

theorem byteRange (n : Nat) (h : n < 4294967296) : valid (encode n) := by
  simp [valid,encode]
  omega

theorem wordRange (v : Bytes) (h : valid v) : decode v < 4294967296 := by
  unfold valid at h
  unfold decode
  omega

theorem roundTrip (n : Nat) : decode (encode n) = n := by
  simp [encode,decode]
  omega

theorem canonical (v : Bytes) (h : valid v) : encode (decode v) = v := by
  cases v
  simp [valid] at h
  simp [encode,decode]
  omega

theorem injective (u v : Bytes) (hu : valid u) (hv : valid v)
    (h : decode u = decode v) : u = v := by
  rw [← canonical u hu, h, canonical v hv]

theorem recordRoundTrip (words : List Nat) :
    (words.map encode).map decode = words := by
  induction words with
  | nil => rfl
  | cons _ _ ih => simp only [List.map_cons,roundTrip,ih]

theorem recordSize (words : List Nat) (h : words.length = 12) :
    (words.map encode).length * 4 = 48 := by simp [h]

theorem order : decode ⟨1,2,3,4⟩ = 16909060 := by decide
end Octets
