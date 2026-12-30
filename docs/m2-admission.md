# Job admission before reading input

A single resource-root owner evaluates one consistent snapshot before opening any input or dispatching to a pre-existing worker. An authenticated human session has actor code 1 and an authorized automation session has code 2. Both require current session and policy references, an unexpired monotonic time, exact image binding, a live slot and independent authorization. Any requested deployment change (new mount, image override, new container, privilege or extra capability) sets a nonzero changes word. There is no path or command argument in this interface.

The origin and destination are physical host references. The trusted adapter resolves input policy and the intersection of all ancestor transfer permissions. Remote use and transferable output each require both permissions. A local-only derivative may stay on its origin. All permission bits are canonical. The root supplies a byte ceiling and the sum of committed and pending charges. The requested charge must be positive and fit the remaining ceiling. The caller owns serialization through reservation and must recheck after any change. A positive verdict cannot create a slot or act as a reusable grant.

## Verification scope

The record contains twenty unsigned 64-bit fields (160 bytes). The function takes it by value, has two returns and makes no calls or stores. Check used bytes against the ceiling before subtracting. The mathematical contract uses unbounded addition. The implementation never forms a wrapping sum.

Run `bash tools/verification/worker-ci admission NEW_BATCH`. Linux AMD64 batch `admission-ci-01` checked eight Lean declarations and 40 replay cases including a 4 GiB boundary and the largest 64-bit charge. Frama-C WP proved all 191 obligations. CBMC checked ten properties and six witnesses for a single call on arbitrary inputs with unwind bound five. Seven mutations individually removed expiry, image, deployment, route, inheritance, budget or authorization protections. All were detected. GCC and Clang passed debug and release builds and the four sanitizer controls passed after 21 TSan startup conflicts.

Library batch `lib-ci-05` linked 25 suites with each of four archives. These checks cover the decision on trusted inputs. They do not authenticate sessions, parse a client request, identify the actual image or account for concurrent ownership.
