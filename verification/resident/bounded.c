// SPDX-License-Identifier: AGPL-3.0-only
#include "resident.h"
void check_resident(void)
{
    struct cf_completion m;
    uint32_t p,t;
    uint32_t live;
    __CPROVER_havoc_object(&m);
    __CPROVER_havoc_object(&p);
    __CPROVER_havoc_object(&t);
    __CPROVER_havoc_object(&live);
    const uint32_t r = cf_consume(p,t,m,live);
    const _Bool allowed = live == 1 && t && p >= 1 && p <= 5 &&
        cf_decode32(m.ticket) == t && cf_decode32(m.event) == p &&
        cf_decode32(m.evidence) == 1;
    __CPROVER_assert((r != 0) == allowed, "resident.exact");
    __CPROVER_assert(!r || r == (p == 5 ? 2 : p+1), "resident.phase");
    if (r && t != UINT32_MAX)
        __CPROVER_assert(cf_consume(r,t+1,m,1) == 0, "resident.replay");
#ifdef WITNESSES
    __CPROVER_cover(r == 2 && p == 1);
    __CPROVER_cover(r == 2 && p == 5);
    __CPROVER_cover(r == 3);
    __CPROVER_cover(r == 4);
    __CPROVER_cover(r == 5 && t == UINT32_MAX);
    __CPROVER_cover(!r && live == 128);
#endif
}
