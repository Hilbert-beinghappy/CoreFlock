// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_range.h"

/*@ logic integer cf_max = 18446744073709551615;
    logic integer cf_padding(integer x, integer a) =
        a == 0 ? 0 : (x % a == 0 ? 0 : a - x % a);
    logic integer cf_start(integer x, integer a) = x + cf_padding(x,a);
*/

/*@ requires \valid(out);
    assigns *out;
    ensures \result == 0 || \result == 1;
    ensures (\result == 1) <==> y <= cf_max - x;
    ensures \result == 0 ==> *out == \old(*out);
    ensures \result == 1 ==> *out == x + y;
*/
uint32_t cf_add(uint64_t x, uint64_t y, uint64_t *out)
{
    if (y > UINT64_MAX - x) return 0u;
    *out = x + y;
    return 1u;
}

/*@ requires \valid(out);
    assigns *out;
    ensures \result == 0 || \result == 1;
    ensures (\result == 1) <==> (y == 0 || x <= cf_max / y);
    ensures \result == 0 ==> *out == \old(*out);
    ensures \result == 1 ==> *out == x * y;
*/
uint32_t cf_mul(uint64_t x, uint64_t y, uint64_t *out)
{
    if (y != 0u && x > UINT64_MAX / y) return 0u;
    *out = x * y;
    return 1u;
}

/*@ requires \valid(out);
    assigns *out;
    ensures \result == 0 || \result == 1;
    ensures (\result == 1) <==> (a > 0 && cf_padding(x,a) <= cf_max - x);
    ensures \result == 0 ==> *out == \old(*out);
    ensures \result == 1 ==> *out == cf_start(x,a);
*/
uint32_t cf_align(uint64_t x, uint64_t a, uint64_t *out)
{
    if (a == 0u) return 0u;
    const uint64_t rem = x % a;
    const uint64_t pad = rem == 0u ? 0u : a - rem;
    return cf_add(x, pad, out);
}

/*@ requires \valid(out);
    assigns *out;
    ensures \result == 0 || \result == 1;
    ensures (\result == 1) <==> (s.lo <= s.hi && n > 0 && a > 0 && cf_start(s.lo,a) + n <= s.hi);
    ensures \result == 0 ==> (out->left.lo == \old(out->left.lo) &&
        out->left.hi == \old(out->left.hi) &&
        out->body.lo == \old(out->body.lo) &&
        out->body.hi == \old(out->body.hi) &&
        out->right.lo == \old(out->right.lo) &&
        out->right.hi == \old(out->right.hi));
    ensures \result == 1 ==> (out->left.lo == s.lo &&
        out->left.hi == cf_start(s.lo,a) &&
        out->body.lo == cf_start(s.lo,a) &&
        out->body.hi == cf_start(s.lo,a) + n &&
        out->right.lo == cf_start(s.lo,a) + n &&
        out->right.hi == s.hi);
*/
uint32_t cf_carve(struct cf_span s, uint64_t n, uint64_t a, struct cf_plan *out)
{
    uint64_t p = 0;
    if (!n || s.lo > s.hi || !cf_align(s.lo, a, &p)) return 0u;
    if (p > s.hi || n > s.hi - p) return 0u;
    const uint64_t q = p + n;
    *out = (struct cf_plan){{s.lo, p}, {p, q}, {q, s.hi}};
    return 1u;
}

/*@ requires \valid(out);
    assigns *out;
    ensures \result == 0 || \result == 1;
    ensures (\result == 1) <==> (l.lo <= l.hi && r.lo <= r.hi && l.hi == r.lo);
    ensures \result == 0 ==> (out->lo == \old(out->lo) &&
        out->hi == \old(out->hi));
    ensures \result == 1 ==> (out->lo == l.lo &&
        out->hi == r.hi);
*/
uint32_t cf_merge(struct cf_span l, struct cf_span r, struct cf_span *out)
{
    if (l.lo > l.hi || r.lo > r.hi || l.hi != r.lo) return 0u;
    /* Exclusive output. No failure or observation between these stores. */
    out->lo = l.lo;
    out->hi = r.hi;
    return 1u;
}
