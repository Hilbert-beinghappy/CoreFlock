# Isolated Linux mapping experiment

Use a fresh 1 GiB cgroup with zero swap allowance, no network, no host mounts, a read-only root, a bounded temporary executable directory and no additional capabilities. Allow at most 822,083,584 B of locked memory. Require current permission on each endpoint. The executable operates on an isolated local mapping. It never offers a slot or uses the data path.

Each episode reserves a private anonymous range, disables huge pages and dumps, touches each 4 KiB page and attempts a lock. Inspect the overlapping entries of the current process in smaps while the mapping is live and stable. Require complete measurement fields, no file or shared backing, no mergeable pages, no swapped bytes and exactly one matching mapping. Inspect the process lock count before, during and after. Unmap and check that the range is absent before the next generation. Publish only counts, synthetic episode numbers, action order and outcome.

The diagnostic uses 4,096 pages. It includes a second acquisition, an actual short lock, cancellation after locking, a stopped lock call and controlled invalid evidence. A deliberately split range tests ambiguity. Reject one byte over the helper budget or a nonzero swap allowance before mapping. The last two are policy fixtures. Never relax swap limits or induce an OOM. Full-size episodes use 200,704 pages, twice in sequence. Begin this separate batch only after both diagnostic runs pass. No wall clock, host continuity or Windows reclaim claim follows from a Linux sample.

The trace columns are requested bytes, action sequence as digits, first failed action, cancellation and mapping verdict. Action 8 reports a preflight refusal. Zero in the last column means no positive sample. A failed lock call is simulated before the syscall. The short lock actually locks one page less. File backing and missing count controls change the measured evidence before the predicate. Cancellation is injected at the lock boundary. The live kernel, system calls, procfs parser and host observer must be reported separately from the Lean and C decisions.

The same process now performs a single-site capacity control immediately after the second successful 16 MiB diagnostic. It writes a pattern across the entire diagnostic interval, reads it back, inverts each byte and checks it again. A single site has 805,306,368 stable bytes. The 16,777,216 exchange bytes are unavailable to stable requests. Refuse both one byte over stable capacity and the 1,610,612,736-byte object before mapping. The full-size lock diagnostics still reserve the stable and exchange ranges together. They do not increase usable object capacity.

### Volatile block diagnostic

After verifying the second 16 MiB mapping, use eight consecutive 2 MiB blocks for independent local tests on A and B. Fill directly with Linux getrandom, rejecting shortfall or zero progress. Before readback, record SHA-256 for each original and its bytewise complement. Restore the original in place. The table holds 512 bytes. Use a separate calculation for the application transform. Verify every original before updating it, then verify every updated block. A one-bit data change and stale version must fail. Clear the range and table before unlocking, including on a failed check.

The proof covers fill offsets, range separation, restoration and acceptance decisions. The kernel entropy source, OpenSSL digest, mapping and cleanup are runtime dependencies. This offline exercise has no remote ownership or capacity claim.

The first full acquisition also exercises 384 stable blocks per endpoint. Keep the last eight blocks out of the payload and check their pre-touch markers. The digest table occupies 24,576 bytes. Clear the entire 822,083,584-byte mapping before releasing the lock. The second full acquisition checks that the original reservation is available again. These are independent offline measurements of two 768 MiB payloads.

In Linux AMD64 batch `guest-ci-07`, the full runs recorded these cgroup peaks and mapping samples. The peak includes container overhead. The last column covers executable setup, both acquisitions and release on the guest clock. It excludes network transfers and cannot establish the formal trial budget.

| Worker | Peak bytes | Locked bytes per acquisition | Mapping swap bytes | Elapsed seconds |
| --- | ---: | ---: | ---: | ---: |
| A | 827604992 | 822083584 | 0 | 3.72 |
| B | 827600896 | 822083584 | 0 | 3.59 |

### Fresh full-size tenant

Before writing any pre-touch markers on the second full mapping, read all 822,083,584 bytes and require zero throughout. Require a strictly newer local epoch, reject the saved completion for the previous tenant, and admit only a matching completion with full zero-read coverage. Repeat the 384-block workload with fresh random contents, then verify the wipe again. This test checks a remapped anonymous range within a process. It makes no claim about physical frame identity or remote lease reconciliation.

Linux AMD64 batch `guest-ci-08` recorded 7.71 seconds and a peak of 827,564,032 bytes on A, 7.00 seconds and 827,019,264 bytes on B. Each worker completed both acquisitions with 822,083,584 bytes locked and zero mapping swap. Epoch 12 rejected the saved epoch 11 completion and a coverage count short by one byte. Both accepted the current completion with full coverage. The proof covers the admission predicate and scan bounds. The zero reads, locked mapping samples and cleanup were checked at runtime.

### Routing across both passes

Use fixed stable slot numbers within each endpoint. On the first exchange A replaces slot i with V[(5i+1) mod 384]. B replaces slot (5i+1) mod 384 with U[i]. On the second pass A needs V[383-i] and B must supply U[(7i+3) mod 384]. The inverse of 5 modulo 384 is 77. A selects (77 × (766-i)) mod 384 and B selects (5 × ((7i+3) mod 384) + 1) mod 384. These slot numbers exclude the eight scratch blocks. An offline directory replay checks each physical selection against the logical visit schedule before any network trial.

Batch `guest-ci-10` passed both Linux AMD64 directory replays. Each replay checked 768 exchanges against the visit kernel and verified the endpoint halves after each pass. Only directory identifiers moved during this check. The full distributed payload trial remains separate.

### Streaming manifest rehearsal

On the second full acquisition, generate an additional 384 remote-bound originals one block at a time in scratch slot 384. Keep the 384 local originals in their stable slots. The 768 entries occupy exactly 49,152 bytes. Verify both digests per remote-bound entry, clear the staging block before advancing, and retain only digests for these remote-bound blocks. Check the seven untouched scratch slots separately. This offline rehearsal discards the staged bytes and cannot substitute for B receiving them.

Linux AMD64 batch `guest-ci-13` completed both acquisitions in 9.99 seconds on A and 9.64 seconds on B. Peak cgroup usage reached 827,285,504 and 828,014,592 bytes respectively. Both workers reported 768 manifest entries, 49,152 digest bytes and a 2,097,152-byte staging range. These are independent local measurements with network IO excluded.

### Versioned directory replay

For each pass replay all 384 local reads before the first exchange. Supply the independent progress checker with the actual selected directory entry, version, eviction and sequence number. Update versions only after acceptance. A successful replay must reach cursor 1,537 after precisely 1,536 accepted reads. Test stale attempts, old versions, wrong IDs, wrong evictions, missing evidence and duplicate submissions at every cursor. This exercise uses simulated verification evidence for directory metadata only.

Linux AMD64 batch `guest-ci-16` reached cursor 1,537 on each endpoint. Each replay accepted 1,536 reads and rejected all 9,216 negative cases. The mapping and entropy tests also passed independently.

### R06 local release and independent reuse

The small guest diagnostic now also starts with a 16 MiB private locked mapping and a synthetic stop in a single-threaded owner. After the final read the owner clears and scans every byte, unlocks, checks its locked count and unmaps. Only then does it fork a separate local consumer. The consumer locks a new mapping, writes and reads every byte, clears it and releases it. The parent requires a successful child exit. All observations below are cumulative nanoseconds from the stop marker on each local monotonic clock.

| Worker | Last read | Clear verified | Unlocked | Unmapped | Child wrote all | Child verified all |
|---|---:|---:|---:|---:|---:|---:|
| A | 87 | 4,741,296 | 5,144,788 | 5,431,780 | 11,285,320 | 15,238,671 |
| B | 100 | 4,096,834 | 4,414,017 | 4,620,497 | 11,238,667 | 14,692,018 |

Remote Linux batch guest-ci-17 audited 126 Lean declarations, passed 128 CBMC checks and covered 24 witnesses. The proof covers ordered evidence, byte count and elapsed time accounting. Both hosts ran release SHA-256 `7aaf8d1bf42f3c073872aec4c4bd508d3df4e90276a12d3eff63537ef96c0837` and passed the small and 784 MiB regressions. All four containers were removed.

This tests Linux guest reuse in one cgroup with disposable data. The measurements include fork and allocation. They do not identify physical frames, measure Windows reclaim or exercise revocation of a live remote loan.

### R07 borrower termination and full reloan

A single owner holds a locked anonymous shared 16 MiB mapping. Its child fills the entire mapping and returns its generation over a pipe. The owner saves that reply for replay. The child exits normally, acknowledges cancellation by exit status, or is killed while awaiting a command. The owner retains the reference until it reaps the child and checks the specific termination status. It verifies the original contents, clears every byte, scans for zero and unlocks. A live reference, a short scan or the saved generation must block admission. After relocking the same range in the new generation the owner fills and reads the entire range, with a second stale reply check before readback. Finally it clears, unlocks and unmaps the range.

Remote Linux batch guest-ci-18 audited 129 declarations, passed 131 CBMC properties and covered 27 witnesses. A and B each passed all three cases with 16,777,216 bytes scanned and zero references at each handoff. Small and full guest traces matched between endpoints and all containers were removed. The release digest was `944d4acf1453b230e0d2cef78e523dc268a022c9348040a23fae4d1f3c2fd71f`. Formal checks cover eligibility given the observations. The process and memory effects are runtime tests. This local test does not establish distributed lease reconciliation or continuous host residency.

### Shared M2 and M3 budget preflight

The guest fixture tests the same budget predicate at scales 1 and 4. One unit includes 822,083,584 bytes of locked slots, 33,554,432 bytes each for transport and control, 50,331,648 bytes for other processes and 134,217,728 bytes of reserve. The 4 GiB profile therefore requires 3,288,334,336 locked bytes before counting any previous locks or additional protected buffers. Extra locked transport storage also counts against the transport ceiling. Check each subtraction before using it.

Batch guest-ci-20 audited 133 declarations including equivalence to the original small-pool predicate. CBMC passed 155 checks and covered 30 witnesses. Runtime examples rejected a missing page, a one-byte process overrun, swap, a short ancestor limit and a prior charge of UINT64_MAX. Both A and B passed the existing small and 784 MiB regressions under 1 GiB limits. The large profile uses synthetic inputs only. This check neither grants an allocation nor validates the source of the counters.

### M3 single-host control and large guest mapping

With an approved 4 GiB offline worker budget, add the explicit `large` argument to `tools/verification/guest-ci BATCH large`. The default remains the two 1 GiB diagnostics. The small-mode runner also requires the large entry point to refuse its lower lock limit. The large worker first exercises a 16 MiB allocation and rejects the 6,442,450,944-byte logical request against the stable-slot ceiling before attempting that allocation.

Each large cycle pre-touches one continuous anonymous mapping in four adjacent ranges using the bounded touch kernel. The process locks the entire mapping in one call. The mapping predicate checks ownership, generation, full coverage, page size, residency, locking, permissions, sharing and swap before and after the full write and readback. The worker clears and scans the mapping before unlocking and checking removal. The second cycle also scans the new allocation for zero before pre-touch and rejects the old completion and a byte-short scan.

Linux AMD64 batch guest-ci-23 audited 139 declarations, passed 164 CBMC properties and covered 33 witnesses. Both hosts ran release SHA-256 `07d24b0a8694a01697b8640f2f724c17c8e4b87094c162e42fdbd2dde56aca89`. Each worker completed two cycles with 3,288,334,336 bytes resident and locked, zero sampled swap and a cgroup limit of 4,294,967,296 bytes. Peak charges were 3,312,189,440 bytes on A and 3,298,181,120 bytes on B. The local execution windows were 9.82 and 8.14 seconds. All six containers were removed. The tests ran separately with synthetic fill patterns. They establish the guest controls only. A simultaneous distributed workload, real entropy and Windows backing require separate evidence.

### M3 directory replay

The large profile also replays both passes over two 1,536-slot directories. On pass two, the local lookup uses 1,229 as the inverse of 5 modulo 1,536. Lean checks the lookup against Visit, uniqueness on both sides and the exact length of a completed Progress trace. The C loop tries six invalid records per read, including a duplicate at the next cursor.

In guest-ci-25 both Linux workers reported 6,144 reads, cursor 6,145, 36,864 rejections and 3,072 exchanges. The batch audited 148 declarations, passed all 179 CBMC checks and covered 35 witnesses. The small, full and large traces matched across workers and all six containers were removed. Release SHA-256 was `957a3ebd3e4e4584235fec90bf1e2cb7f7d3a06150224704f68103d3d33e0f5c`. This replay moves directory entries only. It does not transfer payloads between workers.

## Isolated guest handoff

Each single-vCPU HCS VM had 5,120 MiB and no network, GPU or data disk. Its host observed one matching VID 5095 event with pinning enabled. The kernel reported no PCI configuration access. The first root filesystem layout failed at pivot_root in runs 163–164. Run 165 lacked switch_root and the isolated kernel halted. Run 166 exposed an unlimited child swap setting. Runs 167–168 used a tmpfs root and verified a 4,294,967,296-byte parent and container limit with zero swap allowance in both groups before launching the route check. The Docker daemon warned about swap support, so the test set and read back the child limit directly under the already constrained parent.

Runs 169 and 170 used the guest-ci-26 release. Each worker passed the 16 MiB control, refused 6 GiB locally, then wrote, verified, erased and released two generations of 3,288,334,336 bytes. Parent peaks were 3,296,362,496 and 3,296,419,840 bytes.

The separate `handoff` mode starts with a fully written, locked 3,136 MiB mapping marked MADV_DONTFORK. A second process starts its monotonic clock before requesting the memory. Its only release signal comes after the holder checks the last byte, wipes and verifies every byte, unlocks and unmaps. The receiver then locks and writes 3 GiB, records the deadline endpoint and verifies every byte. A late write returns failure even if readback succeeds. The 5-second threshold includes the request and all work through the last store.

Elapsed nanoseconds from the local request, using guest-ci-27 release `af0d8601d3d16b2895bdf8916e207c5d80d824ee421b57765a787d462f13a513`:

| Run | Last access | Wipe verified | Unlocked | Unmapped | Written | Read back | Parent peak bytes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| A 171 | 15118 | 1946756373 | 1975983521 | 2024772592 | 2697772789 | 3411710670 | 3295817728 |
| B 172 | 6600 | 1508929400 | 1534972800 | 1578628100 | 2119029000 | 2770132400 | 3295936512 |

Both receivers verified 3,221,225,472 bytes. Both groups reported zero sampled swap and zero high, max and OOM events. The temporary VMs, startup images and traces were removed. These two offline samples establish local reuse in the guest. They do not measure withdrawal during a live exchange, the return of memory to a Windows process or a worst-case deadline.
