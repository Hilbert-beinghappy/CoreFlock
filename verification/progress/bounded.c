// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_progress.h"
void check_progress(void)
{
    uint32_t n,a,c;
    struct cf_progress_record e;
    __CPROVER_havoc_object(&n);
    __CPROVER_havoc_object(&a);
    __CPROVER_havoc_object(&c);
    __CPROVER_havoc_object(&e);
    const uint32_t t = cf_progress(n,a,c,e);
    __CPROVER_assert(!t || (c && c < t && t-c == 1 && t <= 6145), "progress.step");
    __CPROVER_assert(!t || (a && a == e.attempt && e.seq == c), "progress.identity");
    __CPROVER_assert(!t || (e.verified == 1 && e.final_version == 2), "progress.verified");
    __CPROVER_assert(!t || (e.input == 1 || e.input == 2), "progress.version");
    __CPROVER_assert(!t || (e.outbound == 2 ? e.evict < 3072 :
                     e.outbound == 0 && e.evict == UINT32_MAX), "progress.eviction");
    __CPROVER_assert(!t || (e.id < 3072 && e.id != e.evict), "progress.distinct");
#ifdef WITNESSES
    __CPROVER_cover(t == 2);
    __CPROVER_cover(t == 386 && n == 384);
    __CPROVER_cover(t == 1537 && n == 384);
    __CPROVER_cover(t == 6145);
    __CPROVER_cover(!t && c == 6145);
#endif
}
