# Four-device ingress scope

This configuration supersedes the earlier two-device listener proposal. A, B, W and D may each initiate connections to the other three on TCP ports 47461 and 47462. Membership covers the two enrolled addresses of each node. Mac clients and all other sources are excluded from those ports on those four devices. Unrelated destinations and all other previously permitted traffic retain their access.

The finite model checks 12 directed pairs, both port numbers and four source/destination family combinations. Logical family combinations do not imply actual cross-family routing. A separate application decision confines M2–M5 capacity data to A and B. Neither network membership nor a successful handshake is sufficient to admit a job.

The model assumes the current node-only network with no additional subnet routes. Resolve and verify the actual enrolled endpoints before applying any policy. Preserve SSH and any unrelated settings. Changes to addressing, routes, devices or forwarding require revalidation. No forwarding target may be a management interface.

## Explicit source lists

For each destination, list only the three other worker identities. Both address families for a given device count as the same identity. These lists describe network access, with no claim about local loopback enforcement. Keep the existing UDP permission separate from TCP. On the four destinations the valid TCP port ranges outside the service are 1–47460 and 47463–65535.
