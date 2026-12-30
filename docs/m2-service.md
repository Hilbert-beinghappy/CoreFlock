# One resident session

The sole event loop starts in phase 1 for a fresh authenticated pair. The 32-byte snapshot contains eight unsigned 32-bit words in order. Phase, event, local generation reference, observed reference, control health, data health, live lease and completed evidence. References bind the full job, attempt, peer and channel generation. They are local handles, never recycled within the process. Both lanes and the local monotonic deadline and revocation check must be current at each transition.

| Phase | Only permitted event with local evidence | Next |
|---|---|---|
| 1 Binding | 1 Both HELLO records verified | 2 |
| 2 Idle | 2 New authorized request with reserved capacity | 3 |
| 3 Receiving | 3 Exact final receipt and digest verified | 4 |
| 4 Prepared | 4 Directory commit and peer confirmation recorded | 5 |
| 5 Settling | 5 All obligations discharged | 2 |

All other inputs enter terminal phase 0, including missing evidence, EOF, expiry, cancellation and stale completions. The adapter must close on an I/O failure even between events. Reconnection needs new authority. Failure preserves outstanding obligations and any durable commit for recovery. This transition never publishes or releases memory itself.

V01, V04 and V10 require verified length and contents before preparation. V02, V03, V05 and V08 require exclusive current authority and ordered completion. V06 and V09 require settlement before reuse. A peer cannot choose the phase or attest the four flags. The adapter serializes transitions and supplies local evidence. These assumptions require separate integration tests.
