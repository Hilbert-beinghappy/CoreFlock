// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_trial.h"
/*@ assigns \nothing;
    behavior done:
      assumes a == 0 || a >= 7 || (a == 1 && f != 0);
      ensures \result == 0;
    behavior unlock:
      assumes a == 5 || (a == 4 && f == 0 && c != 0);
      ensures \result == 6;
    behavior release:
      assumes a == 6 || (a == 1 && f == 0 && c != 0) || (2 <= a && a <= 3 && (f != 0 || c != 0)) || (a == 4 && f != 0);
      ensures \result == 7;
    behavior work:
      assumes 1 <= a && a <= 4 && f == 0 && c == 0;
      ensures \result == a + 1;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_trial(uint32_t a, uint32_t f, uint32_t c)
{
    if (a == CF_END || a >= CF_UNMAP || (a == CF_MAP && f != 0)) {
        return CF_END;
    }
    if (a == CF_SAMPLE || (a == CF_LOCK && f == 0 && c != 0)) {
        return CF_UNLOCK;
    }
    if (a == CF_UNLOCK || f != 0 || c != 0) {
        return CF_UNMAP;
    }
    return a + 1u;
}
