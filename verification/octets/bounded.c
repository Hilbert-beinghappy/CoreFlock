// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_octets.h"

void check_octets(void)
{
    uint32_t n;
    struct cf_octets v;
    __CPROVER_havoc_object(&n);
    __CPROVER_havoc_object(&v);
    const struct cf_octets w = cf_encode32(n);
    const uint32_t m = cf_decode32(v);
    const struct cf_octets back = cf_encode32(m);
    __CPROVER_assert(n == cf_decode32(w), "octets.word");
    __CPROVER_assert(v.a == back.a && v.b == back.b && v.c == back.c && v.d == back.d, "octets.bytes");
    __CPROVER_assert(m == (((uint32_t)v.a << 24) | ((uint32_t)v.b << 16) |
                       ((uint32_t)v.c << 8) | v.d), "octets.order");
#ifdef WITNESSES
    __CPROVER_cover(n == 0);
    __CPROVER_cover(n == UINT32_MAX);
    __CPROVER_cover(n == 0x01020304u && w.a == 1 && w.d == 4);
    __CPROVER_cover(m == UINT32_MAX);
    __CPROVER_cover(m == 256 && v.c == 1);
    __CPROVER_cover(m == 0x80000000u && v.a == 128);
#endif
}
