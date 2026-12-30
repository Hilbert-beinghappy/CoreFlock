// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_SLOT_H
#define CF_SLOT_H

#include <stdint.h>

enum cf_phase {
    CF_FREE, CF_RESERVED, CF_LIVE, CF_BUSY, CF_DRAIN, CF_WAIT, CF_ISOLATED
};

enum cf_action {
    CF_RESERVE, CF_ACQUIRED, CF_EMPTY, CF_PARTIAL, CF_BORROW, CF_DONE,
    CF_REVOKE, CF_LOST, CF_CLEARED, CF_RECONCILED
};

/* Zero-initialize once per new pool. Never reset a live generation. */
struct cf_slot {
    uint32_t phase;
    uint32_t gen;
    uint32_t seq;
    uint32_t used;
};

struct cf_event {
    uint32_t kind;
    uint32_t gen;
    uint32_t seq;
    uint32_t size;
};

/* Single local owner only. Caller authenticates completion and cleanup evidence.
 * Returns 1 for one committed transition, 0 without changing the slot otherwise.
 * Neither structure is a wire format. See docs/m1-slot.md for the protocol. */
uint32_t cf_step(struct cf_slot *s, struct cf_event e);

#endif
