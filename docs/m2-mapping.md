# Exact anonymous mapping evidence

Before a worker can offer slots, it must check one fresh, complete observation of its reserved anonymous region. Mode 0 checks only a 16 MiB diagnostic mapping (16,777,216 B). Mode 1 requires all 392 M2 slots (822,083,584 B). Never substitute the diagnostic for a pool. The decision returns 0 for refusal, 1 for a successful diagnostic or 2 for a successful pool observation. A caller requiring a pool must compare with 2. No observation by itself authorizes dispatch.

The fixture and the input structure have the same twenty unsigned 64-bit fields in this order.

| Fields | Meaning |
| --- | --- |
| mode, pid, epoch, base, need | Requested class, live process, non-reused allocation generation, start address and length in bytes |
| owner, observed, lo, hi, count | Observed process, allocation generation, start, exclusive end and number of covering mappings |
| page, size, rss, anon, locked | Base page size and the four byte counts for this exact mapping |
| swap, file, shared, ksm, flags | Swapped, file-backed, shared and merged bytes, followed by evidence flags |

Only a single aligned mapping with exact coverage qualifies. Missing fields, conversion errors, ambiguous records or a failed read invalidate the sample. Before setting a flag, check the entire interval. Bits 0 through 5 certify successful write touches on every page, successful locking, private read/write non-executable anonymous memory, exclusion from dumps, non-mergeable memory and a complete current observation. All six must be set, with no other bits. The caller converts kernel counts to bytes with checked multiplication. It must sample without concurrent reuse or remapping, keep the original request independent of the observation, invalidate on revocation and account for all other allocations.

V01 and V10 require equal byte counts and ordered bounds. V02 and V03 require a unique mapping and a matching live allocation. V04 and V07 exclude alternate backing and unverified copies. V05, V06, V08 and V09 require separate release, quarantine, authority and progress evidence. The decision has one read-only input and no commit or cleanup action. The typed tests in Lean define both the behavior guards and the ACSL printer input. The printer, C layout and translation, Linux evidence collection, guest-to-host backing and continuous retention remain separate trust or measurement boundaries. Addresses and identities in the fixtures are synthetic.
