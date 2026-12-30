// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TEST_PING_H
#define CF_TEST_PING_H
#include "cf_octets.h"

struct ping { struct cf_octets generation, seq, sender, lane; };
_Static_assert(sizeof(struct ping) == 16, "ping width");

static inline struct ping packet(uint32_t g, uint32_t n, uint32_t sender, uint32_t lane)
{
    return (struct ping){cf_encode32(g),cf_encode32(n),cf_encode32(sender),cf_encode32(lane)};
}

static inline int match_pair(uint32_t g, uint32_t n, uint32_t sender, struct ping c, struct ping d)
{
    return g && n && n <= 200 && (sender == 1 || sender == 2) &&
        cf_decode32(c.generation) == g && cf_decode32(d.generation) == g &&
        cf_decode32(c.seq) == n && cf_decode32(d.seq) == n &&
        cf_decode32(c.sender) == sender && cf_decode32(d.sender) == sender &&
        cf_decode32(c.lane) == 1 && cf_decode32(d.lane) == 2;
}
#endif
