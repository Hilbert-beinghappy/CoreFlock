// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_trial.h"

void check_trial(void)
{
    uint32_t a, f, c;
    __CPROVER_havoc_object(&a);
    __CPROVER_havoc_object(&f);
    __CPROVER_havoc_object(&c);
    const uint32_t table[4][8] = {
        {0,2,3,4,5,6,7,0}, {0,0,7,7,7,6,7,0},
        {0,7,7,7,6,6,7,0}, {0,0,7,7,7,6,7,0}
    };
    const uint32_t r = cf_trial(a, f, c);
    const uint32_t row = (f != 0 ? 1u : 0u) + (c != 0 ? 2u : 0u);
    __CPROVER_assert(r == (a < 8 ? table[row][a] : 0), "trial.table");
    __CPROVER_assert(!r || (r > a && r <= 7), "trial.forward");
    __CPROVER_assert(r != 5 || (a == 4 && !c && !f), "trial.sample");
    __CPROVER_assert(!(f || c) || !r || r >= 6, "trial.stop");
#ifdef WITNESSES
    __CPROVER_cover(a == 4 && r == 5);
    __CPROVER_cover(a == 1 && f && !r);
    __CPROVER_cover(a == 4 && c && r == 6);
    __CPROVER_cover(a == 4 && f && r == 7);
    __CPROVER_cover(a == 6 && c && f && r == 7);
    __CPROVER_cover(a == UINT32_MAX && !r);
#endif
}
