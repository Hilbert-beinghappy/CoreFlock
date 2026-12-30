# Four-worker private TCP check

The four enrolled workers used temporary loopback responders behind private Tailscale TCP forwarding. The management machine carried no probe payload. Each response had to match the destination role and port, including the channel number. The clients on A, B and D ran on Windows. W used its existing containerized Tailscale node for both directions. No application credentials or capacity data were sent.

The [policy model](m1-mesh.md) passed twelve Lean declarations in batch `mesh-02`. The saved policy was read back and compared with the reviewed address set, seven grants, unchanged SSH settings and twelve policy test cases. The network controls cover both address families. The live checks below used IPv4 only.

| Source | Destination | TCP 47461 first attempt | TCP 47462 first attempt | Repeat of both |
|---|---|---|---|---|
| A | B | pass | pass | — |
| A | W | failed | pass | pass |
| A | D | pass | pass | — |
| B | A | pass | pass | — |
| B | W | pass | pass | — |
| B | D | pass | pass | — |
| W | A | pass | failed | pass |
| W | B | pass | pass | — |
| W | D | pass | pass | — |
| D | A | pass | pass | — |
| D | B | pass | pass | — |
| D | W | pass | pass | — |

The initial pass rate was 22 of 24. A reported a connection exception for one check. W did not return the expected line for another. Repeating both channels in both affected directions produced four matches. The cause of the two initial failures was not established.

Each direction has at least one successful check on each port. This preliminary route check does not qualify a pair for D06. That requires the actual worker containers, mutual authentication, stale-attempt rejection, independent channel budgets, sustained traffic, revocation under load, disconnection recovery and cleanup evidence. The network policy grants no authority to place M2–M5 data outside A and B.

A separate post-run read found no test forwarding left on any node. W retained only its existing port 22 forward and had no remaining loopback test listeners. The other three had no active forwards. None reported public forwarding. The four-worker access policy remains in place. Future worker endpoints must be bound to the verified local service before forwarding starts.
