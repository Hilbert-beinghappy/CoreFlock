// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_HELLO_H
#define CF_HELLO_H
#include <stdint.h>

/* Local authority followed by a decoded peer record. Never transmit this struct. */
struct cf_hello {
    uint32_t kind, lane, here, peer, job, attempt, boot, remote, binding, policy;
    uint32_t version, features, rx_kind, rx_lane, sender, receiver;
    uint32_t rx_job, rx_attempt, sender_boot, receiver_boot, rx_binding, rx_policy;
};

uint32_t cf_hello_ready(struct cf_hello v);
#endif
