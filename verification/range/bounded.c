// SPDX-License-Identifier: AGPL-3.0-only
/* One operation per CBMC build. All prior output and neighbor bytes are
   symbolic. Multiplication and alignment use the finite families below. */
#include "cf_range.h"
#include <stdint.h>

#if defined(CHECK_ADD) + defined(CHECK_MUL) + defined(CHECK_ALIGN) + defined(CHECK_CARVE) + defined(CHECK_MERGE) != 1
#error Select exactly one range operation
#endif

_Static_assert(sizeof(struct cf_span) == 16, "no unobserved span padding");
_Static_assert(sizeof(struct cf_plan) == 48, "no unobserved plan padding");

#if defined(CHECK_MERGE) || defined(CHECK_CARVE)
static _Bool same_span(struct cf_span x, struct cf_span y)
{
    return x.lo == y.lo && x.hi == y.hi;
}
#endif

#if defined(CHECK_CARVE)
typedef struct cf_plan result;
static _Bool same(result x, result y)
{
    return same_span(x.left, y.left) && same_span(x.body, y.body) && same_span(x.right, y.right);
}
#elif defined(CHECK_MERGE)
typedef struct cf_span result;
#define same same_span
#else
typedef uint64_t result;
static _Bool same(result x, result y)
{
    return x == y;
}
#endif

#if defined(CHECK_ADD)
#define ENTRY range_add
#elif defined(CHECK_MUL)
#define ENTRY range_mul
#elif defined(CHECK_ALIGN)
#define ENTRY range_align
#define ALIGNED(a) cf_align(x, (a), &out[1])
#elif defined(CHECK_CARVE)
#define ENTRY range_carve
#define ALIGNED(a) cf_carve((struct cf_span){x, hi}, n, (a), &out[1])
#else
#define ENTRY range_merge
#endif

void ENTRY(void)
{
    result out[3];
    __CPROVER_havoc_object(&out);
    const result before = out[0], old = out[1], after = out[2];
    result expected = old;
    uint32_t ok;
    _Bool allow;

#if defined(CHECK_ADD)
    uint64_t x, y;
    __CPROVER_havoc_object(&x);
    __CPROVER_havoc_object(&y);
    ok = cf_add(x, y, &out[1]);
    allow = x <= UINT64_MAX - y;
    if (allow) expected = x + y;
#ifdef WITNESSES
    __CPROVER_cover(ok == 1 && x == UINT64_MAX - 1 && y == 1);
    __CPROVER_cover(ok == 0 && x == UINT64_MAX && y == 1);
#endif

#elif defined(CHECK_MUL)
    /* Small operands 0..7, and four consecutive values at each boundary.
       The cases call the implementation with literal divisors separately. */
    uint32_t family, seed;
    __CPROVER_havoc_object(&family);
    __CPROVER_havoc_object(&seed);
    __CPROVER_assume(family < 6);
    const uint64_t d = seed & 3u;
    if (family == 0) {
        const uint64_t x = seed & 7u, y = (seed >> 3) & 7u;
        ok = cf_mul(x, y, &out[1]);
        allow = 1;
        expected = x * y;
    } else if (family == 1) {
        ok = cf_mul(UINT64_MAX - d, 0, &out[1]);
        allow = 1;
        expected = 0;
    } else if (family == 2) {
        ok = cf_mul(UINT64_MAX - d, 1, &out[1]);
        allow = 1;
        expected = UINT64_MAX - d;
    } else if (family == 3) {
        const uint64_t x = UINT64_C(4294967294) + d;
        ok = cf_mul(x, UINT64_C(4294967296), &out[1]);
        allow = x <= UINT32_MAX;
        if (allow) expected = x << 32;
    } else if (family == 4) {
        const uint64_t x = UINT64_C(6148914691236517204) + d;
        ok = cf_mul(x, 3, &out[1]);
        allow = x <= UINT64_C(6148914691236517205);
        if (allow) expected = x + x + x;
    } else {
        ok = cf_mul(d, UINT64_MAX, &out[1]);
        allow = d <= 1;
        if (allow) expected = d == 0 ? 0 : UINT64_MAX;
    }
#ifdef WITNESSES
    __CPROVER_cover(family == 0 && ok == 1);
    __CPROVER_cover(family == 1 && d == 0 && ok == 1);
    __CPROVER_cover(family == 2 && d == 0 && ok == 1);
    __CPROVER_cover(family == 3 && d == 2 && ok == 0);
    __CPROVER_cover(family == 4 && d == 1 && ok == 1);
    __CPROVER_cover(family == 4 && d == 2 && ok == 0);
    __CPROVER_cover(family == 5 && d == 2 && ok == 0);
#endif

#elif defined(CHECK_ALIGN) || defined(CHECK_CARVE)
    /* Start 0..31 or U-31..U for a=0,1,8,U. Non-power-of-two a=6
       uses 12..19. The upper bound and request length are unrestricted. */
    uint32_t family, seed;
    __CPROVER_havoc_object(&family);
    __CPROVER_havoc_object(&seed);
    __CPROVER_assume(family < 5);
    const uint64_t d = seed & 31u;
    uint64_t x = (seed & 32u) ? UINT64_MAX - d : d;
    uint64_t start = 0;
#ifdef CHECK_CARVE
    uint64_t hi, n;
    __CPROVER_havoc_object(&hi);
    __CPROVER_havoc_object(&n);
#endif
    if (family == 0) {
        ok = ALIGNED(0);
        allow = 0;
    } else if (family == 1) {
        ok = ALIGNED(1);
        allow = 1;
        start = x;
    } else if (family == 2) {
        ok = ALIGNED(8);
        allow = x <= UINT64_MAX - 7;
        if (allow) start = (x + 7) & (UINT64_MAX - 7);
    } else if (family == 3) {
        x = 12 + (seed & 7u);
        ok = ALIGNED(6);
        allow = 1;
        start = x == 12 ? 12 : x <= 18 ? 18 : 24;
    } else {
        ok = ALIGNED(UINT64_MAX);
        allow = 1;
        start = x == 0 ? 0 : UINT64_MAX;
    }
#ifdef CHECK_ALIGN
    if (allow) expected = start;
#ifdef WITNESSES
    __CPROVER_cover(family == 0 && ok == 0);
    __CPROVER_cover(family == 1 && x == UINT64_MAX && ok == 1);
    __CPROVER_cover(family == 2 && x == UINT64_MAX && ok == 0);
    __CPROVER_cover(family == 2 && x == UINT64_MAX - 7 && ok == 1);
    __CPROVER_cover(family == 3 && x == 13 && ok == 1);
    __CPROVER_cover(family == 4 && x == 1 && ok == 1);
#endif
#else
    allow = allow && n != 0 && start <= hi && n <= hi - start;
    if (allow)
        expected = (struct cf_plan){ {x, start}, {start, start + n}, {start + n, hi} };
    if (ok == 1) {
        struct cf_span front = {0, 0}, restored = {0, 0};
        const uint32_t first = cf_merge(out[1].left, out[1].body, &front);
        const uint32_t second = cf_merge(front, out[1].right, &restored);
        __CPROVER_assert(first == 1 && second == 1 && restored.lo == x && restored.hi == hi,
                         "range.round-trip");
    }
#ifdef WITNESSES
    __CPROVER_cover(family == 0 && n == 1 && hi > x && ok == 0);
    __CPROVER_cover(family == 1 && x == UINT64_MAX - 1 && hi == UINT64_MAX && n == 1 && ok == 1);
    __CPROVER_cover(family == 1 && x == 0 && hi == UINT64_MAX && n == 0 && ok == 0);
    __CPROVER_cover(family == 1 && x > hi && n == 1 && ok == 0);
    __CPROVER_cover(family == 2 && x == 3 && hi == 14 && n == 7 && ok == 0);
    __CPROVER_cover(family == 2 && x == 3 && hi == 23 && n == 7 && ok == 1);
    __CPROVER_cover(family == 3 && x == 13 && hi == 24 && n == 6 && ok == 1);
    __CPROVER_cover(family == 4 && x == 0 && hi == UINT64_MAX && n == UINT64_MAX && ok == 1);
#endif
#endif

#else
    struct cf_span l, r;
    __CPROVER_havoc_object(&l);
    __CPROVER_havoc_object(&r);
    ok = cf_merge(l, r, &out[1]);
    allow = l.lo <= l.hi && l.hi == r.lo && r.lo <= r.hi;
    if (allow) expected = (struct cf_span){l.lo, r.hi};
#ifdef WITNESSES
    __CPROVER_cover(ok == 1 && l.lo == 0 && l.hi == r.lo && r.hi == UINT64_MAX);
    __CPROVER_cover(ok == 1 && l.lo == UINT64_MAX && r.hi == UINT64_MAX);
    __CPROVER_cover(ok == 0 && l.lo == 0 && l.hi == 4 && r.lo == 3 && r.hi == 8);
    __CPROVER_cover(ok == 0 && l.lo == 0 && l.hi == 4 && r.lo == 5 && r.hi == 8);
#endif
#endif

    __CPROVER_assert(ok == allow, "range.exact-decision");
    __CPROVER_assert(!ok || same(expected, out[1]), "range.result");
    __CPROVER_assert(ok || same(old, out[1]), "range.refusal");
    __CPROVER_assert(same(before, out[0]) && same(after, out[2]), "range.neighbors");
}
