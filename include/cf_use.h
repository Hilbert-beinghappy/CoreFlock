// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_USE_H
#define CF_USE_H

#include "cf_slot.h"

struct cf_evidence {
    uint32_t slot, owner, gen, revision;
    uint32_t used, until, grant, holder;
};

enum cf_verdict {
    CF_REJECT_EVIDENCE = 0,
    CF_KEEP = 1,
    CF_END_USE = CF_REVOKE,
    CF_UNKNOWN_USE = CF_LOST
};

/* The local controller binds one verified snapshot to the current slot.
 * Only CF_END_USE and CF_UNKNOWN_USE are ledger actions. Apply them in
 * this same exclusive window with the current generation and sequence.
 * A rejection never authorizes further access. See docs/m1-use.md. */
uint32_t cf_use(struct cf_slot s, uint32_t slot, uint32_t owner,
                uint32_t revision, uint32_t now, struct cf_evidence e);
#endif
