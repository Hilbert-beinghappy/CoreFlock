// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_lane.h"
void check_lane(void)
{
    uint32_t k,t,e,c,r,n,l,b;
    __CPROVER_havoc_object(&k);
    __CPROVER_havoc_object(&t);
    __CPROVER_havoc_object(&e);
    __CPROVER_havoc_object(&c);
    __CPROVER_havoc_object(&r);
    __CPROVER_havoc_object(&n);
    __CPROVER_havoc_object(&l);
    __CPROVER_havoc_object(&b);
    const uint32_t d = cf_lane(k,t,e,c,r,n,l,b);
    const int active = k == 1 && t <= 18000000 && c && (uint64_t)e+c < t && !r && n <= t;
    const int sent = d != 0 && d != UINT32_MAX;
    __CPROVER_assert((d != UINT32_MAX) == active, "lane.active");
    __CPROVER_assert(sent == (active && n <= e && b &&
                      ((!l && b <= 1024) || (l == 1 && b <= 16384))), "lane.send");
    __CPROVER_assert(!sent || (d == e+1 && d+c <= t), "lane.reserve");
    __CPROVER_assert(!sent || d > n, "lane.advance");
    __CPROVER_assert(!sent || !r, "lane.revoke");
    __CPROVER_assert(!sent || !cf_lane(k,t,e,c,r,d,l,b), "lane.retry");
#ifdef WITNESSES
    __CPROVER_cover(sent && e > 7200000 && b == 16384);
    __CPROVER_cover(sent && d+c == 18000000 && !l && b == 1024);
    __CPROVER_cover(!d && n > e && b == 1 && !l);
    __CPROVER_cover(d == UINT32_MAX && !k && t == 18000000);
    __CPROVER_cover(d == UINT32_MAX && n == UINT32_MAX && !r);
#endif
}
