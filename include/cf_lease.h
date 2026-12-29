// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_LEASE_H
#define CF_LEASE_H

#include "cf_slot.h"

struct cf_lease {
    uint32_t mode;
    uint32_t boot;
    struct cf_slot slot;
};

struct cf_notice {
    uint32_t kind;
    uint32_t boot;
    uint32_t gen;
    uint32_t evidence;
};

/* Local serialized decisions for one version and one pair of endpoints.
 * Start with { .boot = 1 }. Recover only through authenticated ordered replay.
 * The controller validates the current receipt before setting evidence to 1.
 * Never accept this structure directly from a peer. See docs/m1-lease.md.
 * Returns 1 for a state change and 0 with the entire record preserved. */
uint32_t cf_lease_step(struct cf_lease *s, struct cf_notice e);

#endif
