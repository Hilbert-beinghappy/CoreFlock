# Private transport preflight

Two Linux AMD64 containers ran OpenSSL 3.0.13 with separate keys for each lane. The identical imported root layer had SHA-256 `a3e81e266394614ed14d914cd9e0e72070a221c315a1e885038489ba4099d288`. Each container ran as UID 1000 with a read-only root, no capabilities, no network interface beyond loopback, no published ports, a 256 MiB memory limit and zero swap allowance. Keys lived on private tmpfs. The dispatcher exchanged public certificates only for trust establishment.

A connected over a Unix socket to its host forwarder. The encrypted TCP stream crossed the private overlay to a temporary forward on B, then crossed the Windows to Linux loopback path and a second Unix socket. B ran a temporary independent engine with bridging and firewall management disabled. No change to the host firewall was needed.

In run 01 both lanes carried different test lines and returned the expected reversed lines. Both peers required TLS 1.3, pinned the other leaf per lane, checked the expected name and failed on certificate errors. Both server records showed successful verification. The clients reported missing SNI on the Unix transport. The object runs supplied SNI explicitly.

## Object receipts

After tearing down the lane test, start a fresh pair and use one data connection per run. A sends random hexadecimal ASCII. B reads exactly the stated length, hashes the object and echoes it. A checks length and content byte for byte. Each row has one SHA-256 shared by the original, the remote copy and the returned copy. Run 03 repeats the experiment after closing both prior dispatch sessions, replacing both containers, restarting the temporary engine and exchanging fresh certificates.

| Run | Bytes | Round trip µs | SHA-256 |
| --- | ---: | ---: | --- |
| 02 | 8192 | 110706 | `430889722471c05bf5ab53a6f4e98a16662026fb2f0760af6c9ce8cb7f57e657` |
| 02 | 262144 | 255669 | `158ce8dd93f18ee2aab3426249402b1b22af83435b7df61db843918fedb0f7a8` |
| 02 | 2097152 | 1775741 | `71755ccc604d3dde7a43c99633e62e023061c894c6770eccd2979f3d4f4f5f09` |
| 03 | 8192 | 45919 | `4613014917bd3d80541f5d9de1cf2e3199d6cf856d6b2e4c124166fa082cbc5d` |
| 03 | 262144 | 247517 | `f7ed9447df816eba3166d093334ecb049d582cc3f629471b76741b460837eb2e` |
| 03 | 2097152 | 1642667 | `2eb47ffa278578154fe5aceeaa2b85de11ffc18ea1507cc536918946123757a3` |

The interval uses the initiating shell wall clock from the start of the write to the end of the matching read. It includes shell overhead, remote hashing and any remaining handshake time. Only one object per size was sent per run. These times cannot establish warm latency or sustained throughput. No payload went through the dispatcher.

These probes exercise routing and certificate checks with existing tools. They do not execute the C admission function. D06 still requires live job and generation binding, wrong-peer and stale-session controls, directional failure and recovery, accounting, and cancellation under saturation. The tests do not establish survival of an active job across operator logout.

Each run ended with removal of the private forward and both containers. Final checks found no temporary listeners or socket directories, no probe image on A, and no remaining engine on B.

## Rejection after key rotation

Run 04 retained only a copy of B's public data leaf for the next negative test. Both workers exited and removed their containers. Run 05 used a new engine on B and new identities on both sides. The same mutual TLS settings were used with one change per connection.

| Lane | Deliberate change | Peer evidence | Completed server handshakes | Response bytes |
| --- | --- | --- | ---: | ---: |
| Control | A presented the current data identity | B saw the data name and failed client verification with code 18. A received alert 48. | 0 | 0 |
| Data | A trusted only the previous data leaf | A saw the new server name and failed verification with code 18. B received alert 48. | 0 | 0 |

Both clients exited with status 1 before the eight-second timeout. The forwarding configuration was cleared and both supervisors returned success after cleanup. These controls test certificate selection. A peer with a valid current certificate and stale application metadata must still be rejected by the worker protocol.
