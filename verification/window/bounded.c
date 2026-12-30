// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_window.h"
void check_window(void)
{
    uint32_t n,f,x,l,t;
    __CPROVER_havoc_object(&n);
    __CPROVER_havoc_object(&f);
    __CPROVER_havoc_object(&x);
    __CPROVER_havoc_object(&l);
    __CPROVER_havoc_object(&t);
    const uint32_t d = cf_window(n,f,x,l,t);
    const int valid = (n == 384 || n == 1536) && f && x && l;
    /* Window.exact proves this expansion equals three whole trials. */
    const uint64_t full = n == 384 ? 36ULL*f + 72ULL*x + 3ULL*l
                                   : 144ULL*f + 288ULL*x + 3ULL*l;
    __CPROVER_assert((d != 0) == (valid && full <= t), "window.fit");
    __CPROVER_assert(!d || d == full, "window.exact");
    __CPROVER_assert(d <= t, "window.limit");
    __CPROVER_assert(!d || d > 3ULL*l, "window.cleanup");
    __CPROVER_assert(full <= UINT32_MAX || !d, "window.wide");
    __CPROVER_assert(n != 384 || t > 18000000 || f+2ULL*x < 500000 || !d,
                     "window.saturated");
    __CPROVER_assert(n != 384 || f != 139719 || x != 217004 || t > 18000000 || !d,
                     "window.locked75");
#ifdef WITNESSES
    __CPROVER_cover(n == 384 && f == 139719 && x == 217004 && l == 1 && t == 18000000 && !d);
    __CPROVER_cover(n == 384 && f == 99999 && x == 200000 && l == 12 && d == 18000000);
    __CPROVER_cover(d == UINT32_MAX);
    __CPROVER_cover(d && d == t && n == 1536);
    __CPROVER_cover(valid && !d && full > UINT32_MAX);
    __CPROVER_cover(d == 111);
    __CPROVER_cover(valid && !d && t == 7200000);
#endif
}
