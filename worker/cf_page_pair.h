// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_PAGE_PAIR_H
#define CF_PAGE_PAIR_H
#include <stdint.h>

/* Logical id is the array index. Positions [0,786432) are on A, the rest on B.
 * Flags 1 and 3 mean valid clean and valid dirty. A nonzero pending ticket
 * excludes new loans. Digest and content version follow the logical id. */
struct cf_page {
    uint32_t position, epoch, version, loans, flags, policy, last, pending;
};
_Static_assert(sizeof(struct cf_page) == 32, "R10 directory entry");

struct cf_page_pair { struct cf_page a,b; };

static inline int cf_page_ready(struct cf_page p, uint32_t ticket)
{
    return p.position < 1572864 && p.epoch && p.epoch < UINT32_MAX && p.version &&
           !p.loans && (p.flags == 1 || p.flags == 3) && p.policy &&
           p.last < ticket && p.pending == ticket;
}

/* Pure proposal for the single directory owner. Verification covers both
 * payloads, bindings and active policy. Rejection leaves reservations intact
 * until the caller settles the attempt. */
static inline struct cf_page_pair cf_page_exchange(struct cf_page_pair pair,
    uint32_t ticket, uint32_t verified, uint32_t cancelled)
{
    if (!cf_page_ready(pair.a,ticket) || !cf_page_ready(pair.b,ticket) ||
        pair.a.policy != pair.b.policy || verified != 1 || cancelled ||
        (pair.a.position < 786432) == (pair.b.position < 786432)) return pair;
    const uint32_t x = pair.a.position;
    const uint32_t epoch = pair.a.epoch > pair.b.epoch ? pair.a.epoch : pair.b.epoch;
    pair.a.position = pair.b.position;
    pair.b.position = x;
    pair.a.epoch = pair.b.epoch = epoch+1;
    pair.a.last = pair.b.last = ticket;
    pair.a.pending = pair.b.pending = 0;
    return pair;
}
#endif
