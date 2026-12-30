// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_touch.h"

void check_touch(void)
{
    uint8_t region[12290];
    uint32_t n, t, k;
    __CPROVER_havoc_object(&region);
    __CPROVER_havoc_object(&n);
    __CPROVER_havoc_object(&t);
    __CPROVER_havoc_object(&k);
    __CPROVER_assume(k < sizeof region);
    const _Bool ok = n && n <= 200704 && t < 256;
    __CPROVER_assume(!ok || n <= 3);
    const uint8_t before = region[k], left = region[0], right = region[12289];
    const _Bool write = ok && (k == 1 || (n >= 2 && k == 4097) || (n == 3 && k == 8193));
    const uint32_t code = cf_touch(&region[1], n, t);
    __CPROVER_assert(code == (ok ? n : 0), "touch.return");
    __CPROVER_assert(region[k] == (write ? t : before), "touch.content");
    __CPROVER_assert(region[0] == left && region[12289] == right, "touch.guards");
#ifdef WITNESSES
    __CPROVER_cover(code == 3 && k == 8193 && t == 255);
    __CPROVER_cover(code == 1 && k == 4097 && t == 0);
    __CPROVER_cover(code == 2 && k == 8192 && t == 1);
    __CPROVER_cover(code == 0 && !n && !t);
    __CPROVER_cover(code == 0 && n == 200705 && t == 1);
    __CPROVER_cover(code == 0 && n == 200704 && t == 256);
#endif
}
