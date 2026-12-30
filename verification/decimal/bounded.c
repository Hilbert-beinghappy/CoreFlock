// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_decimal.h"
void check_decimal(void)
{
    struct cf_decimal d;
    uint64_t c,next;
    __CPROVER_havoc_object(&d);
    __CPROVER_havoc_object(&c);
    __CPROVER_havoc_object(&next);
    const struct cf_decimal t = cf_digit(d,c);
    const struct cf_decimal u = cf_digit(t,next);
    __CPROVER_assert(t.state == 1 || (t.state == 2 && !t.value), "decimal.range");
    __CPROVER_assert(t.state != 1 || (c >= 48 && c <= 57), "decimal.ascii");
    __CPROVER_assert(t.state != 1 || (t.value/10 == d.value && t.value%10 == c-48), "decimal.exact");
    __CPROVER_assert(t.state != 2 || (u.state == 2 && !u.value), "decimal.terminal");
    __CPROVER_assert(t.value || u.state == 2, "decimal.zero");
    __CPROVER_assert(d.state < 2 || t.state == 2, "decimal.stale");
#ifdef WITNESSES
    __CPROVER_cover(t.value == UINT64_MAX);
    __CPROVER_cover(t.value == 9007199254740993ULL);
    __CPROVER_cover(t.state == 1 && !t.value);
    __CPROVER_cover(t.state == 1 && u.state == 1);
    __CPROVER_cover(t.state == 2 && c == 58);
    __CPROVER_cover(d.value == UINT64_MAX/10 && d.state == 1 && c == 54 && t.state == 2);
#endif
}
