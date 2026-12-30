# Two-pass RAM visit order

Use 384 stable slots per endpoint in the small pool and 1536 in the large pool. An event has four unsigned 32-bit fields in order, slot count per endpoint, pass number, side and index. Side 0 names the local block to check and then send. Side 1 names the remote block to receive. Block numbering is global and zero-based. Reject all invalid requests with UINT32_MAX before looking up storage.

| Pass | Local block | Remote block |
| --- | --- | --- |
| 1 | i | N + ((5i + 1) mod N) |
| 2 | 2N − 1 − i | (7i + 3) mod N |

Finish all local checks before the first exchange of a pass. On pass one, verify originals before inversion and promotion to version two. The second pass only reads version two. Check actual completion records separately. The schedule supplies no content, storage authority, or proof of residency.
