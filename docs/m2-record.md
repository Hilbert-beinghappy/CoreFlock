# One-shot handshake probe

For the live diagnostic, one process emits a control or data record and a separate verifier consumes exactly one record from its bounded input. The transport adapter must isolate the frame, including its boundary. The verification stream ends after this frame. A trailing byte, short input or read failure rejects the sample. The persistent TLS stream itself remains open across the exchange.

Use the authenticated endpoint and assigned lane to choose the receiver's local expectation. The initiator emits HELLO for both lanes. The listener replies only after checking both HELLOs. The initiator checks both ACKs. Both sides compare each direction against the same nonzero binding generation. Keep the diagnostic job, policy and boot references local to the disposable pair. Never reuse them for resource grants. Bounded input, transport authority, process lifetime, revocation and record provenance are external assumptions. The procedure measures a handshake only.
