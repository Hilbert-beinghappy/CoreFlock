# M2 worker admission

Two independent Linux AMD64 Docker workers share no files. A local preflight has no network, no published ports, a read-only root filesystem, a non-root user, no device grants or capabilities and no external mounts. It reads its effective cgroup and process limits. A successful local check permits only the next local diagnostic. It never authorizes work on a peer.

| Per-worker budget | Bytes |
|---|---:|
| 384 stable slots | 805306368 |
| 8 exchange slots | 16777216 |
| Transport | 33554432 |
| Directory and control | 33554432 |
| Other process costs | 50331648 |
| Protected headroom | 134217728 |
| Hard cap | 1073741824 |

The first two entries must be locked. Include prior charges and page-rounded extra buffers in both process limits. Extra locked transport bytes consume the transport allowance. Reject any missing measurement. A larger ancestor ceiling cannot increase this worker's budget. This preflight assumes a single worker and a single in-flight exchange per endpoint. The model uses natural numbers. A fixed-width implementation must establish the same bounds before arithmetic.

V01 covers the byte partition and half-open slots. V02 and V09 require a single accounting domain with all helpers included. V03, V04, V05 and V10 require external evidence of the intended peer, both independently authenticated channels for the current attempt, path restrictions and verified mappings. V06 and V08 require an independent control path and local revocation. V07 is outside the RAM test. Evidence flags are assumptions. Network policy, authentication, cleanup, residency and liveness need separate runtime tests.
