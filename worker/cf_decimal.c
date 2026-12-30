// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_decimal.h"
/*@ assigns \nothing;
    behavior accept:
      assumes ((d.state == 0 && d.value == 0) || (d.state == 1 && d.value > 0)) && c >= 48 && c <= 57 && 10 * d.value + (c - 48) <= 18446744073709551615;
      ensures \result.value == 10 * d.value + (c - 48) && \result.state == 1;
    behavior reject:
      assumes !(((d.state == 0 && d.value == 0) || (d.state == 1 && d.value > 0)) && c >= 48 && c <= 57 && 10 * d.value + (c - 48) <= 18446744073709551615);
      ensures \result.value == 0 && \result.state == 2;
    complete behaviors;
    disjoint behaviors;
*/
struct cf_decimal cf_digit(struct cf_decimal d, uint64_t c)
{
    if (!((d.state == 0 && d.value == 0) || (d.state == 1 && d.value > 0)) ||
        c < 48 || c > 57 || d.value > UINT64_MAX/10 ||
        (d.value == UINT64_MAX/10 && c > 53))
        return (struct cf_decimal){0,2};
    return (struct cf_decimal){10*d.value + (c-48),1};
}
