// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_site.h"
static int current(struct cf_site v)
{
    return v.host && v.root && v.engine && v.worker && v.epoch && v.live == 1 &&
        v.trusted == 1 && v.host == v.seen_host && v.root == v.seen_root &&
        v.engine == v.seen_engine && v.worker == v.seen_worker && v.epoch == v.seen_epoch;
}
void check_site(void)
{
    struct cf_site a,b;
    __CPROVER_havoc_object(&a);
    __CPROVER_havoc_object(&b);
    const unsigned ok = cf_site_distinct(a,b);
    const int distinct = a.host != b.host && a.root != b.root && a.engine != b.engine &&
                         a.worker != b.worker;
    __CPROVER_assert(ok <= 1, "site.range");
    __CPROVER_assert(!ok || current(a), "site.left");
    __CPROVER_assert(!ok || current(b), "site.right");
    __CPROVER_assert(!ok || distinct, "site.distinct");
    __CPROVER_assert(!current(a) || !current(b) || !distinct || ok, "site.complete");
    __CPROVER_assert(ok == cf_site_distinct(b,a), "site.symmetric");
#ifdef WITNESSES
    __CPROVER_cover(ok && a.epoch == b.epoch);
    __CPROVER_cover(ok && a.host == UINT32_MAX);
    __CPROVER_cover(!ok && current(a) && current(b) && a.host == b.host && a.engine != b.engine);
    __CPROVER_cover(!ok && current(a) && current(b) && a.host != b.host && a.engine == b.engine);
    __CPROVER_cover(!ok && current(a) && !b.live);
    __CPROVER_cover(!ok && current(a) && b.seen_epoch != b.epoch);
#endif
}
