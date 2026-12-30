// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_authority.h"
void check_authority(void)
{
    uint32_t p,k,t,e,c,r;
    __CPROVER_havoc_object(&p);
    __CPROVER_havoc_object(&k);
    __CPROVER_havoc_object(&t);
    __CPROVER_havoc_object(&e);
    __CPROVER_havoc_object(&c);
    __CPROVER_havoc_object(&r);
    const uint32_t d = cf_authority(p,k,t,e,c,r);
    const int valid = ((!p && k < 2 && t <= 7200000) ||
                       (p == 1 && k == 1 && t <= 21600000)) &&
                      c && (uint64_t)e+c < t && !r;
    __CPROVER_assert((d != 0) == valid, "authority.fit");
    __CPROVER_assert(!d || d+e+c == t, "authority.reserve");
    __CPROVER_assert(!d || t <= 7200000 || (p == 1 && k == 1), "authority.special");
    __CPROVER_assert(!d || !r, "authority.revoke");
    __CPROVER_assert(!d || d < 21600000, "authority.limit");
#ifdef WITNESSES
    __CPROVER_cover(d == 1 && p == 1);
    __CPROVER_cover(d && t == 7200000 && !p);
    __CPROVER_cover(d && e >= 7200000);
    __CPROVER_cover(!d && !k && p == 1 && t == 21600000);
    __CPROVER_cover(!d && c == UINT32_MAX);
#endif
}
