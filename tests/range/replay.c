#include "cf_range.h"

#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

_Static_assert(__STDC_VERSION__ == 201710L && CHAR_BIT == 8, "C17 byte model");
_Static_assert(sizeof(struct cf_span) == 16 && offsetof(struct cf_span, lo) == 0 &&
               offsetof(struct cf_span, hi) == 8, "span ABI");
_Static_assert(sizeof(struct cf_plan) == 48 && offsetof(struct cf_plan, left) == 0 &&
               offsetof(struct cf_plan, body) == 16 && offsetof(struct cf_plan, right) == 32,
               "plan ABI");

/* Exactly five decimal uint64_t fields. The last row may end at EOF. */
static int read_row(uint64_t row[5])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 5; ++i) {
        uint64_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint64_t digit = (uint64_t)(c - '0');
            if (value > (UINT64_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 4) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    return !ferror(stdin) && (c == '\n' || c == EOF) && row[0] <= 4 ? 1 : -1;
}

/* Check adjacency and the earliest aligned start before testing both merge orders. */
static int reconstruct(struct cf_span parent, uint64_t n, uint64_t a, struct cf_plan plan)
{
    const uint64_t p = plan.body.lo, q = plan.body.hi;
    if (!n || !a || p < parent.lo || q < p || q > parent.hi ||
        p % a != 0 || p - parent.lo >= a || q - p != n ||
        plan.left.lo != parent.lo || plan.left.hi != p ||
        plan.right.lo != q || plan.right.hi != parent.hi) return 0;

    struct cf_span prefix = {0}, suffix = {0}, first = {0}, second = {0};
    return cf_merge(plan.left, plan.body, &prefix) == 1 &&
           prefix.lo == parent.lo && prefix.hi == q &&
           cf_merge(prefix, plan.right, &first) == 1 &&
           first.lo == parent.lo && first.hi == parent.hi &&
           cf_merge(plan.body, plan.right, &suffix) == 1 &&
           suffix.lo == p && suffix.hi == parent.hi &&
           cf_merge(plan.left, suffix, &second) == 1 &&
           second.lo == parent.lo && second.hi == parent.hi;
}

static int replay(const uint64_t row[5])
{
    const uint64_t x = row[1], y = row[2], z = row[3], w = row[4];
    const struct cf_plan initial = {{41, 42}, {43, 44}, {45, 46}};
    struct cf_plan out = initial;
    uint32_t ok;
    switch (row[0]) {
    case 0: ok = cf_add(x, y, &out.left.lo); break;
    case 1: ok = cf_mul(x, y, &out.left.lo); break;
    case 2: ok = cf_align(x, y, &out.left.lo); break;
    case 3:
        ok = cf_carve((struct cf_span){x, y}, z, w, &out);
        if (ok == 1 && !reconstruct((struct cf_span){x, y}, z, w, out)) return 0;
        break;
    case 4:
        ok = cf_merge((struct cf_span){x, y}, (struct cf_span){z, w}, &out.left);
        break;
    default: return 0;
    }
    if (ok > 1 || (!ok && memcmp(&out, &initial, sizeof out) != 0)) return 0;
    if (row[0] < 3 && out.left.hi != initial.left.hi) return 0;
    if (row[0] != 3 && (memcmp(&out.body, &initial.body, sizeof out.body) != 0 ||
                        memcmp(&out.right, &initial.right, sizeof out.right) != 0)) return 0;
    return printf("%" PRIu32 " %" PRIu64 " %" PRIu64 " %" PRIu64 " %" PRIu64
                  " %" PRIu64 " %" PRIu64 "\n",
                  ok, out.left.lo, out.left.hi, out.body.lo, out.body.hi,
                  out.right.lo, out.right.hi) > 0;
}

int main(void)
{
    uint64_t row[5];
    size_t count = 0;
    int status;
    while ((status = read_row(row)) == 1) {
        ++count;
        if (!replay(row)) {
            fprintf(stderr, "invalid result or write failure at row %zu\n", count);
            return 1;
        }
    }
    if (status < 0 || count == 0) {
        fprintf(stderr, "invalid input at row %zu\n", count + 1);
        return 2;
    }
    return fflush(stdout) == EOF ? 1 : 0;
}
