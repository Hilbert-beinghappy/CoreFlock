// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_decision.h"
void check_decision(void)
{
    uint32_t g,i,h,j,s,e;
    __CPROVER_havoc_object(&g);
    __CPROVER_havoc_object(&i);
    __CPROVER_havoc_object(&h);
    __CPROVER_havoc_object(&j);
    __CPROVER_havoc_object(&s);
    __CPROVER_havoc_object(&e);
    const uint32_t d = cf_decision(g,i,h,j,s,e);
    const int valid = g && i && g == h && i == j && s >= 1 && s <= 4 &&
                      e >= 1 && (e <= s || e == 4);
    __CPROVER_assert((d != 0) == valid, "decision.accept");
    __CPROVER_assert(!d || (d >= s && d <= 4 && d-s <= 1), "decision.range");
    __CPROVER_assert((d > s) == (valid && s == e && e < 4), "decision.effect");
    __CPROVER_assert(cf_decision(g,i,h,j,d,e) == d, "decision.replay");
    __CPROVER_assert(!d || e != 4 || d == s, "decision.query");
    __CPROVER_assert(!cf_decision(g,i,h,j,0,e), "decision.freeze");
#ifdef WITNESSES
    __CPROVER_cover(d == 2 && s == 1);
    __CPROVER_cover(d == 3 && s == 2);
    __CPROVER_cover(d == 4 && s == 3);
    __CPROVER_cover(d == 4 && e == 3 && s == 4);
    __CPROVER_cover(d == 2 && e == 4);
#endif
}
