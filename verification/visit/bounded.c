// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_visit.h"
void check_visit(void)
{
    uint32_t n,p,s,i;
    __CPROVER_havoc_object(&n);
    __CPROVER_havoc_object(&p);
    __CPROVER_havoc_object(&s);
    __CPROVER_havoc_object(&i);
    const uint32_t b = cf_visit(n,p,s,i);
    const int ok = (n == 384 || n == 1536) && i < n && s <= 1 && (p == 1 || p == 2);
    __CPROVER_assert((b != UINT32_MAX) == ok, "visit.valid");
    if (ok) {
        __CPROVER_assert(b < 2*n, "visit.range");
        __CPROVER_assert((b < n) == (p == s+1), "visit.half");
        __CPROVER_assert(s || (p == 1 ? b == i : b+i+1 == 2*n), "visit.local");
        __CPROVER_assert(!s || (p == 1 ? b-n == (i*5+1)%n : b == (i*7+3)%n), "visit.remote");
    }
#ifdef WITNESSES
    __CPROVER_cover(ok && b == 0);
    __CPROVER_cover(ok && b == 3071);
    __CPROVER_cover(ok && p == 2 && s && n == 384);
    __CPROVER_cover(ok && p == 1 && s && n == 1536);
    __CPROVER_cover(!ok && i == UINT32_MAX);
#endif
}
