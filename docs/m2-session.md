# Dual-lane session binding

The dialer sends one HELLO on each mutually authenticated lane. The listener compares the decoded fields to its own current authority before generating an ACK. The dialer checks each ACK against its own current authority. Both use the same binding and policy generation. This is one round per lane. Transport identity, bidirectional liveness, policy permissions, clock and cancellation remain local observations. A failed or incomplete exchange closes the pair and requires fresh evidence.

The composition uses the [record predicate](m2-hello.md), [network words](m2-octets.md) and [pair predicate](m2-pair.md). The local role and boot in one authority must be the peer role and boot in the other. Job, attempt, binding and policy must agree. On a valid decoded record the receiving side can recover every field of the sender's authority in local orientation. A lane mix-up, phase replay or stale binding fails even with a current TLS certificate.

V02, V03, V05 and V08 rely on the adapter associating each wire record with its actual authenticated socket, consuming the expected phase once and serializing revocation with admission. V10 requires exact 48-byte reads. The proof covers the fixed word order and full records in the model. No storage transfer, lease, publication or recovery follows from this check.
