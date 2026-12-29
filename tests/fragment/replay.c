#include "cf_range.h"

#include <inttypes.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

_Static_assert(__STDC_VERSION__ == 201710L && CHAR_BIT == 8 && UINT_MAX == UINT32_MAX,
               "C17 byte and event model");
_Static_assert(sizeof(struct cf_plan) == 48, "six words without padding");

enum { PARTS = 8 };

struct pool {
    unsigned unit, mask, epoch;
    unsigned width[PARTS]; /* Only the start of each allocation has a width. */
    unsigned char tag[PARTS];
    unsigned char *data;
};

struct spans {
    struct cf_span run[PARTS];
    unsigned count;
    uint64_t total, largest;
};

static int read_row(unsigned row[4])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 4; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 3) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    if (ferror(stdin) || (c != '\n' && c != EOF)) return -1;
    const unsigned x = row[2], y = row[3];
    switch (row[1]) {
    case 0:
    case 4: return !x && !y ? 1 : -1;
    case 1: return x >= 1 && x <= PARTS && (y == 1 || y == 2) ? 1 : -1;
    case 2: return x < PARTS && !y ? 1 : -1;
    case 3: return x == 2 && y == 1 ? 1 : -1;
    default: return -1;
    }
}

static unsigned bits(unsigned first, unsigned width)
{
    return ((1u << width) - 1u) << first;
}

/* Check every byte, including unselected live allocations and zeroed gaps. */
static int intact(const struct pool *p)
{
    unsigned char block[4096];
    unsigned owned = 0;
    for (unsigned i = 0; i < PARTS; ++i) {
        if (p->width[i] > PARTS - i) return 0;
        const unsigned part = bits(i, p->width[i]);
        if (owned & part) return 0;
        owned |= part;
        if (((owned >> i) & 1u) != (unsigned)(p->tag[i] != 0)) return 0;
        memset(block, p->tag[i], sizeof block);
        for (size_t j = 0; j < p->unit; j += sizeof block) {
            const size_t left = p->unit - j;
            if (memcmp(p->data + i * p->unit + j, block, left < sizeof block ? left : sizeof block))
                return 0;
        }
    }
    return owned == p->mask;
}

/* Compare the merged intervals with a separate count of occupied bits and
 * the longest consecutive sequence of clear bits. */
static int measure(unsigned mask, unsigned unit, struct spans *s)
{
    *s = (struct spans){0};
    unsigned used = 0, current = 0, longest = 0;
    for (unsigned i = 0; i < PARTS; ++i) {
        if (mask & (1u << i)) {
            ++used;
            current = 0;
            continue;
        }
        ++current;
        if (current > longest) longest = current;
        const struct cf_span next = {i * unit, (i + 1u) * unit};
        if (s->count) {
            struct cf_span *last = &s->run[s->count - 1u];
            struct cf_span merged = {17, 29};
            const uint32_t ok = cf_merge(*last, next, &merged);
            if (last->hi == next.lo) {
                if (ok != 1 || merged.lo != last->lo || merged.hi != next.hi) return 0;
                *last = merged;
                continue;
            }
            if (ok || merged.lo != 17 || merged.hi != 29) return 0;
        }
        s->run[s->count++] = next;
    }
    for (unsigned i = 0; i < s->count; ++i) {
        const uint64_t n = s->run[i].hi - s->run[i].lo;
        s->total += n;
        if (n > s->largest) s->largest = n;
    }
    return s->total + used * unit == PARTS * unit && s->largest == longest * unit;
}

/* Check the first successful cut against all aligned starts in the bitmap. */
static int trial(const struct pool *p, unsigned mask, unsigned x, unsigned y, unsigned *first)
{
    struct spans s;
    uint64_t n = 0, a = 0;
    if (!measure(mask, p->unit, &s) || cf_mul(x, p->unit, &n) != 1 ||
        cf_mul(y, p->unit, &a) != 1 || n != x * p->unit || a != y * p->unit) return 0;
    unsigned want = PARTS;
    for (unsigned i = 0; i <= PARTS - x; i += y) {
        if (!(bits(i, x) & mask)) {
            want = i;
            break;
        }
    }
    *first = PARTS;
    for (unsigned i = 0; i < s.count; ++i) {
        const struct cf_span r = s.run[i];
        const struct cf_plan initial = {{11, 12}, {13, 14}, {15, 16}};
        struct cf_plan plan = initial;
        const uint32_t ok = cf_carve(r, n, a, &plan);
        if (!ok) {
            if (memcmp(&initial, &plan, sizeof plan)) return 0;
            continue;
        }
        const uint64_t lo = plan.body.lo, hi = plan.body.hi;
        if (ok != 1 || lo < r.lo || hi < lo || hi > r.hi || hi - lo != n ||
            lo % a || lo - r.lo >= a || plan.left.lo != r.lo || plan.left.hi != lo ||
            plan.right.lo != hi || plan.right.hi != r.hi || (uintptr_t)(p->data + lo) % a)
            return 0;
        *first = (unsigned)(lo / p->unit);
        break;
    }
    return *first == want;
}

static void fill(struct pool *p, unsigned first, unsigned width)
{
    p->epoch = (p->epoch + 1u) % 31u;
    p->width[first] = width;
    for (unsigned i = first; i < first + width; ++i) {
        p->tag[i] = (unsigned char)(1u + i + PARTS * p->epoch);
        memset(p->data + i * p->unit, p->tag[i], p->unit);
    }
    p->mask |= bits(first, width);
}

static int release(struct pool *p, unsigned first)
{
    const unsigned width = p->width[first];
    memset(p->data + first * p->unit, 0, width * p->unit);
    memset(p->tag + first, 0, width);
    p->width[first] = 0;
    p->mask &= ~bits(first, width);
    return intact(p);
}

static int replay(struct pool *p, unsigned op, unsigned x, unsigned y)
{
    if (!intact(p)) return 0;
    const struct pool prior = *p;
    struct spans s;
    if (!measure(p->mask, p->unit, &s)) return 0;
    unsigned reason = 0, first = PARTS, second = PARTS;
    if (op == 1) {
        if (!trial(p, p->mask, x, y, &first)) return 0;
        if (first == PARTS) reason = s.total < x * p->unit ? 1u : 2u;
        else fill(p, first, x);
    } else if (op == 2) {
        if (p->width[x] != 1) reason = 3;
        else if (!release(p, x)) return 0;
    } else if (op == 3) {
        /* The second cut sees a reservation, but neither cut publishes alone. */
        if (!trial(p, p->mask, 1, 1, &first)) return 0;
        if (first != PARTS && !trial(p, p->mask | (1u << first), 1, 1, &second)) return 0;
        if (second == PARTS) {
            if (s.total >= 2u * p->unit) return 0;
            reason = 1;
            first = PARTS;
        } else {
            fill(p, first, 1);
            fill(p, second, 1);
        }
    } else if (op == 4) {
        for (unsigned i = 0; i < PARTS; ++i)
            if (p->width[i] && !release(p, i)) return 0;
        if (p->mask) return 0;
    }
    if (reason && (p->mask != prior.mask || p->epoch != prior.epoch ||
                   memcmp(p->width, prior.width, sizeof p->width) ||
                   memcmp(p->tag, prior.tag, sizeof p->tag))) return 0;
    if (!intact(p) || !measure(p->mask, p->unit, &s)) return 0;
    const uint64_t pct = s.total ? 100u * (s.total - s.largest) / s.total : 101u;
    const unsigned refused = reason == 2 ? x * p->unit : 0;
    return printf("%u %u %u %u %u %" PRIu64 " %" PRIu64 " %" PRIu64 " %" PRIu64 " %u\n",
                  (unsigned)(reason == 0), reason, p->mask, first, second, s.total, s.largest,
                  pct, s.total / p->unit, refused) > 0;
}

static int run(struct pool pools[2])
{
    struct pool *p = NULL;
    unsigned row[4], groups = 0;
    size_t line = 1;
    int status;
    while ((status = read_row(row)) == 1) {
        if (row[1] == 0) {
            if (groups >= 2 || row[0] != pools[groups].unit || (p && p->mask)) break;
            p = &pools[groups++];
            const size_t alignment = 2u * p->unit, size = PARTS * p->unit;
            p->data = aligned_alloc(alignment, size);
            if (!p->data || (uintptr_t)p->data % alignment) {
                fprintf(stderr, "allocation or alignment failure at row %zu\n", line);
                return 1;
            }
            memset(p->data, 0, size);
        }
        if (!p || p->unit != row[0]) break;
        if (!replay(p, row[1], row[2], row[3])) {
            fprintf(stderr, "fragmentation or write failure at row %zu\n", line);
            return 1;
        }
        ++line;
    }
    if (status != 0 || groups != 2 || !p || p->mask) {
        fprintf(stderr, "invalid input at row %zu\n", line);
        return 2;
    }
    return intact(&pools[0]) && intact(&pools[1]) && fflush(stdout) == 0 ? 0 : 1;
}

int main(void)
{
    struct pool pools[2] = {{.unit = 8388608}, {.unit = 4}};
    const int result = run(pools);
    for (unsigned i = 0; i < 2; ++i) {
        if (pools[i].data && pools[i].mask)
            memset(pools[i].data, 0, PARTS * pools[i].unit);
        free(pools[i].data);
    }
    return result;
}
