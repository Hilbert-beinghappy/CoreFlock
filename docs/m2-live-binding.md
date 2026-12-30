# D06 live record checks

The [bounded record probe](m2-record.md) ran in the same isolated setup as the [transport preflight](m2-transport-preflight.md). Both workers checked the AMD64 release SHA-256 `fa85fd35c9123f5511dda8b53cf986b4877e8ee1662e2517ba5ed58e53169955` on the host and inside each container before use. It was mounted read-only. Each run used fresh containers, two separate private TCP forwards, per-lane certificates and mutual TLS 1.3. No task payload or key was sent through the dispatcher.

The C executable produced and verified the binary records. OpenSSL and local shell processes handled sockets, frame extraction and the decision to send both replies only after both checks succeeded. The listener checked each incoming record with its expected lane, phase and current binding. The two diagnostic roles used job 11, attempt 3, boots 4 and 5 and policy 7. The binding was 60000 plus the run number.

* 06 accepted both HELLOs and A verified both ACKs.
* 07 reused the preceding data binding with fresh TLS identities. The data digest matches run 06. The control HELLO was current.
* 08 sent the control HELLO on both sockets. Only the control record passed.
* 09 attempted a truncated data record. The control wait expired before the data result appeared. The run was inconclusive and is excluded below.
* 10 sent 47 bytes on data and a complete control record. After waiting two seconds for the last byte, the adapter passed the partial file to the C verifier, which rejected it. The digest covers 47 bytes. This measures a stalled sender, without establishing how a persistent worker handles TLS shutdown.

Each transmitted digest below matched the receipt at the other end. A verifier exit status of zero indicates success. After a data failure the listener withheld both replies, even with an accepted control record.

| Run | Lane | HELLO SHA-256 | ACK SHA-256 |
| --- | --- | --- | --- |
| 06 | control | `1c875e0a80c714b0ee1fb68a0437d426871beb16b0fac53f59c8b39e486a492e` | `c0cd7e3dbbfc0d92649c010edcdd20db597253c2432a73b0c3db410e67f17f9d` |
| 06 | data | `9820b52ce15aa52895279ee3dd1cb073e92adec1cf29c88cfc649fc9d6f0f068` | `152b035aed76d86a465f7674e7eb79cfbc235f105381be6e43cb868e16526369` |
| 07 | control | `12e02ba86a280d5d2e96852d746ad037394f779841197d762f03056deaddfa2e` | withheld |
| 07 | data | `9820b52ce15aa52895279ee3dd1cb073e92adec1cf29c88cfc649fc9d6f0f068` | withheld |
| 08 | control | `746d24ee1cee8691e04c9086aece7584bb98f41146e212f5cf66d214cc62bce7` | withheld |
| 08 | data | `746d24ee1cee8691e04c9086aece7584bb98f41146e212f5cf66d214cc62bce7` | withheld |
| 10 | control | `b2e4f2dfda25ac602af9e36431d90eaa1edf72337eae5820c71fbfa5f32d0c0d` | withheld |
| 10 | data | `3811c6aa497d070fe975820312318efc1fa3f92cb1903a4d4889cde02cce4f80` | withheld |

Temporary forwards and containers were removed after each run. Final checks found no remaining listeners, temporary probe directories or B engine.

The diagnostic IDs are synthetic. The probe grants no resources. The results leave persistent session management, transaction settlement, metering and saturated cancellation open.
