# Job admission before reading input

A single resource-root owner evaluates one consistent snapshot before opening any input or dispatching to a pre-existing worker. An authenticated human session has actor code 1 and an authorized automation session has code 2. Both require current session and policy references, an unexpired monotonic time, exact image binding, a live slot and independent authorization. Any requested deployment change (new mount, image override, new container, privilege or extra capability) sets a nonzero changes word. There is no path or command argument in this interface.

The origin and destination are physical host references. The trusted adapter resolves input policy and the intersection of all ancestor transfer permissions. Remote use and transferable output each require both permissions. A local-only derivative may stay on its origin. All permission bits are canonical. The root supplies a byte ceiling and the sum of committed and pending charges. The requested charge must be positive and fit the remaining ceiling. The caller owns serialization through reservation and must recheck after any change. A positive verdict cannot create a slot or act as a reusable grant.

## Verification scope

The record contains twenty unsigned 64-bit fields (160 bytes). The function takes it by value, has two returns and makes no calls or stores. Check used bytes against the ceiling before subtracting. The mathematical contract uses unbounded addition. The implementation never forms a wrapping sum.

Run `bash tools/verification/worker-ci admission NEW_BATCH`. Linux AMD64 batch `admission-ci-01` checked eight Lean declarations and 40 replay cases including a 4 GiB boundary and the largest 64-bit charge. Frama-C WP proved all 191 obligations. CBMC checked ten properties and six witnesses for a single call on arbitrary inputs with unwind bound five. Seven mutations individually removed expiry, image, deployment, route, inheritance, budget or authorization protections. All were detected. GCC and Clang passed debug and release builds and the four sanitizer controls passed after 21 TSan startup conflicts.

Library batch `lib-ci-05` linked 25 suites with each of four archives. These checks cover the decision on trusted inputs. They do not authenticate sessions, parse a client request, identify the actual image or account for concurrent ownership.

## R08 remote page test

The [page guard](../worker/cf_page_guard.h) returns 4,096 bytes only for an admitted page with a distinct destination. All other widths and local requests return zero. The caller checks before accessing the buffer. Input permission and the intersection of inherited permissions must each be exactly one.

[PageGuard](../proof/PageGuard.lean) models the denied output as an empty sequence independent of page contents. The C fixture creates a synthetic private page and its complement on A, protects both mappings against access, and submits both descriptors for remote use. A then unmaps both and offers one permitted page. B checks every byte of the public control before acknowledging it. The fixture emits only aggregate results. This exercises trusted policy inputs and a dedicated test transport. Binding the guard to other callers requires separate checks.

Remote Linux batch `page-ci-02` audited 13 Lean declarations. CBMC passed 12 properties and covered nine witnesses. Frama-C WP proved 191 goals for the underlying admission predicate. Both compilers passed the local socket test at two optimization levels. The negative control pages must produce zero read attempts. Only the public control can invoke the payload path.

Run 96 stopped before transmission because the host runtime packages differed. Run 97 used the same verified runtime layer on both endpoints and the GCC release executable `9c869a54698159bc1313d1b1f49a36a31a66e661ec6c735bbbfe3ab14444fa7b`. A denied both protected requests and attempted one page read. B verified 4,096 public bytes. Both endpoints returned zero and both temporary environments were removed.

## R11 single-copy provider loss

The [single-copy policy](../worker/cf_provider_loss.h) accepts rebuildable scratch data only with all four pieces of owner evidence (lawful input, deterministic recipe, permission to retry and approved cost). Volatile data needs explicit loss acceptance. Unknown classes, missing evidence, snapshots and replicated writes are refused before this backend writes anything. A rebuild requires fresh evidence and a strictly larger attempt number. It never changes the outcome of the failed attempt.

The [loss model](../proof/ProviderLoss.lean) checks generation, block and version against the trusted record. For a 768-block or 3,072-block object it returns the exact offset, length and last confirmed version of one missing block. Invalid evidence returns an empty record. The offset uses 64 bits.

The [test](../tests/admission/loss.c) sends one random 2 MiB block from A to a dedicated child on B. The child acknowledges the identifying record after receiving the block. A erases and unmaps its copy before requesting the child exit. B reports that exit only after waiting for the expected status. A reports loss without providing a replacement. The fixture tests a controlled provider exit with a surviving supervisor. It does not establish durability, recovery after a whole-host crash or an end-to-end content digest.

Run 100 used release hash `5e0e19139769e1c71b00e563518fbdc48b204b08be5df10a3e36b67e6ef33663` on both workers. A reported offset 1,608,515,584, length 2,097,152 and version 1 for block 767. Both endpoints returned zero. The containers, forwarding and sessions were removed. Batch `loss-ci-03` audited 21 Lean declarations, passed 22 CBMC checks, covered 13 witnesses and reproduced the range in all four compiler configurations. The 191 WP goals apply to the underlying admission predicate.

## R12 replica decision and corruption injection

The [replica rule](../worker/cf_replica.h) has three outcomes. Isolate an invalid or untrusted page. Deliver a verified current page only under valid authority. Request a replacement only with a verified same-version source and a trusted manifest. A replacement must pass a fresh delivery check. The [Lean model](../proof/Replica.lean) also proves that a quarantined candidate cannot advance.

The [fixture](../tests/admission/replica.c) uses a random 4,096-byte page on A and a separate copy on B. It tests a flipped bit, wrong same-length content, stale version, changed directory identifier and shortened length at four local buffers representing source, receipt, candidate and residence. A checks isolation with absent, stale, revoked, ambiguous and unverified evidence before requesting each replacement. B sends the stored bytes over the authenticated data stream. A rechecks the digest before accepting them. The version is fixed by this test session. The stage buffers model local transitions and the short-length case changes metadata. They do not simulate an interrupted wire transfer or a live directory transaction.

Run 102 used GCC release hash `07bb35d54660a16a4bf0ad763612a992a366ee5e546c210f270adb31f44e6da4`. A isolated all 20 candidates and verified all 20 replacements. Both workers returned zero and cleanup completed. Remote Linux batch `replica-ci-03` audited 28 Lean declarations, passed 28 CBMC properties, covered 16 witnesses and ran the fixture under GCC and Clang at two optimization levels. The formal checks cover the decision rules. Transfer and buffer effects are tested at runtime.

## R04 view boundaries and backpressure

[ViewSpan](../proof/ViewSpan.lean) and [the C planner](../worker/cf_view_span.h) take the remaining request before issuing a local view. An invalid tail rejects the whole request even when the pool is busy. An empty request within the object completes without a loan. An outstanding view on this cursor or no available slot returns busy immediately. On success the result is a byte count through the earlier of the next 2 MiB boundary and the request end. Advance the cursor only after commit. A retry starts at the first uncommitted byte.

Remote Linux batch span-ci-02 audited 33 declarations, checked 46 CBMC properties and covered 22 witnesses. The five new theorems cover the planner, including strict progress and preservation of the exclusive end. WP still covers the underlying admission predicate. GCC and Clang at O0 and O2 ran [128 writes](../tests/admission/span.c) against an independent flat reference, including reverse and pseudorandom ranges. Each run uses three initialized blocks and one 2,097,152-byte scratch block. The test checks busy responses, out-of-bounds requests with unchanged contents and the last representable byte. Reference storage belongs to the offline test. Directory authorization, version commits, physical locking and remote queue behavior require separate validation.
