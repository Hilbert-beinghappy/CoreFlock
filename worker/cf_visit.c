// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_visit.h"

/*@ assigns \nothing;
    behavior firstLocal:
      assumes (n == 384 || n == 1536) && i < n && pass == 1 && side == 0;
      ensures \result == i;
    behavior firstRemote:
      assumes (n == 384 || n == 1536) && i < n && pass == 1 && side == 1;
      ensures \result == n + (5*i + 1) % n;
    behavior secondLocal:
      assumes (n == 384 || n == 1536) && i < n && pass == 2 && side == 0;
      ensures \result == 2*n - 1 - i;
    behavior secondRemote:
      assumes (n == 384 || n == 1536) && i < n && pass == 2 && side == 1;
      ensures \result == (7*i + 3) % n;
    behavior reject:
      assumes !((n == 384 || n == 1536) && i < n && (pass == 1 || pass == 2) && side <= 1);
      ensures \result == 4294967295;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_visit(uint32_t n, uint32_t pass, uint32_t side, uint32_t i)
{
    if ((n != 384 && n != 1536) || i >= n || side > 1 || (pass != 1 && pass != 2))
        return UINT32_MAX;
    if (pass == 1)
        return side ? n + (5u*i + 1u) % n : i;
    return side ? (7u*i + 3u) % n : 2u*n - 1u - i;
}
