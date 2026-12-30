# Single-job worker

One supervisor owns one serialized 4096-byte page test and one result slot for its lifetime. A trusted owner supplies a fresh admission snapshot and a stable nonzero principal ID per command. The principal identifies an authenticated account across sessions. Neither an actor role nor a client-chosen session ID identifies an account. The owner holds the page budget exclusively and pins the approved built-in, input version and site for this worker. Never reuse the worker for a different profile.

A submit uses its positive request ID as the job ID within this worker. An identical retry can read the recorded outcome without executing again. A status query supplies that same ID. Both require current policy approval. Only a new submission needs free capacity. Never reveal another principal's job. The worker reports acceptance before executing the page write and records success only after checking the marker and releasing the mapping. Loss of the worker requires reconciliation by its owner. No durable recovery is claimed.

Build with `gcc-13 -std=c17 -Iworker cli/job.c build-c17/libcoreflock.a -o build-c17/job` after building the [library](README.md). Use the [preview framing rules](m2-preview.md) with the following command shapes.

```json
{"v":1,"op":"submit","request":"7"}
{"v":1,"op":"status","request":"7"}
```

Pass one native 168-byte `struct job_context` per line on trusted descriptor 3. Never expose this descriptor to clients. The 4096-byte charge describes the private mapping only. The process, buffers and kernel overhead require separate budgeting. The test fixture simulates a new authenticated session for each command. It does not exercise network authentication or reconnection.

Lean and CBMC cover the decision and completion conditions. The Linux adapter, mapping calls and replies are checked by integration tests.

The reconnect test keeps the worker and its trusted pipes alive across separate local Linux socket connections. A submitter closes its connection without receiving the acceptance reply. The supervisor drains that reply before forwarding the next command. A different principal receives a denial, then the original principal queries and retries from fresh sessions. This tests loss of the client channel while the worker stays up. The owner still supplies test identities.
