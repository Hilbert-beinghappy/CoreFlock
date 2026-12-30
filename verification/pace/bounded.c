#include "cf_pace.h"

void check_pace(void)
{
    struct cf_pace box[3];
    uint32_t t, l, n, r;
    __CPROVER_havoc_object(&box);
    __CPROVER_havoc_object(&t);
    __CPROVER_havoc_object(&l);
    __CPROVER_havoc_object(&n);
    __CPROVER_havoc_object(&r);
    const struct cf_pace a = box[0], s = box[1], b = box[2];
    const _Bool closed = t >= 7200000 || r || s.ctrl > 7200000 || s.data > 7200000;
    const _Bool c = !closed && !l && n && n < 1025 && t >= s.ctrl;
    const _Bool d = !closed && l == 1 && n && n < 16385 && t >= s.data;
    const uint32_t code = cf_permit(&box[1], t, l, n, r);
    __CPROVER_assert(code == (closed ? 2u : (c || d) ? 1u : 0u), "pace.result");
    __CPROVER_assert(box[1].ctrl == (closed ? 7200001u : c ? t+1u : s.ctrl), "pace.control");
    __CPROVER_assert(box[1].data == (closed ? 7200001u : d ? t+1u : s.data), "pace.data");
    __CPROVER_assert(box[0].ctrl == a.ctrl && box[0].data == a.data, "pace.left");
    __CPROVER_assert(box[2].ctrl == b.ctrl && box[2].data == b.data, "pace.right");
#ifdef WITNESSES
    __CPROVER_cover(code == 1 && !l && n == 1024);
    __CPROVER_cover(code == 1 && l == 1 && n == 16384);
    __CPROVER_cover(code == 0 && n == 16385 && l == 1);
    __CPROVER_cover(code == 0 && l == 1 && t < s.data && n == 1);
    __CPROVER_cover(code == 2 && !r && t == 7200000 && !s.ctrl && !s.data);
    __CPROVER_cover(code == 2 && r && !t && !s.ctrl && !s.data);
#endif
}
