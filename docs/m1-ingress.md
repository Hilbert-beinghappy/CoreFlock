# Paired ingress model

The initial policy permits every tailnet device to reach every other device. Only the initiator may open TCP connections to the worker on ports 47461 (control) and 47462 (data). Replies use the same connections. No reverse listener is required. This is the V03 network condition for the M2 preflight. A policy change alone cannot establish dispatch readiness.

The model covers the TCP, UDP and ICMP traffic of the existing wildcard grant. The address universe is the current tailnet, with two non-overlapping addresses per device. No subnet router or exit node is in scope. The worker complement must omit both addresses. Verify source and destination bindings using the enrolled nodes before each deployment. Stop on address reassignment, additional routes or conflicting grants. Maintain all other ports and existing SSH rules.

The proof checks the union of the grants. Live policy parsing, enforcement, endpoint identity, private forwarding, encryption, revocation and two-channel tests are separate checks. Do not start a listener without verifying effective policy. Keep all actual addresses and identities out of the public repository.
