// SPDX-License-Identifier: AGPL-3.0-only
#include "input.h"
void check_record(void)
{
    struct record m;
    uint32_t phase, lane, g;
    size_t count;
    int clean;
    __CPROVER_havoc_object(&m);
    __CPROVER_havoc_object(&phase);
    __CPROVER_havoc_object(&lane);
    __CPROVER_havoc_object(&g);
    __CPROVER_havoc_object(&count);
    __CPROVER_havoc_object(&clean);
    const uint32_t ok = inspect_record(m,count,clean,phase,lane,g);
    const _Bool possible = clean && count == 48 && (phase == 1 || phase == 2) &&
        (lane == 1 || lane == 2) && g;
    _Bool same = 0;
    if (possible) {
        const struct record expected = emit_record(authority(phase,g),7,phase,lane);
        same = 1;
        for (unsigned i = 0; i < 12; ++i) {
            const struct cf_octets a = m.field[i], b = expected.field[i];
            if (a.a != b.a || a.b != b.b || a.c != b.c || a.d != b.d) same = 0;
        }
    }
    __CPROVER_assert(ok == (possible && same), "record.exact");
    __CPROVER_assert(!ok || (clean && count == 48), "record.complete");
    __CPROVER_assert(!ok || (g && cf_decode32(m.field[10]) == g), "record.current");
#ifdef WITNESSES
    __CPROVER_cover(ok && phase == 1);
    __CPROVER_cover(ok && phase == 2);
    __CPROVER_cover(!ok && count == 47 && clean);
    __CPROVER_cover(!ok && count == 49 && clean);
    __CPROVER_cover(!ok && count == 48 && !clean);
    __CPROVER_cover(!ok && possible && cf_decode32(m.field[10]) != g);
#endif
}
