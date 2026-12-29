// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_range.h"

#include <inttypes.h>
#include <limits.h>
#include <stdio.h>
#include <string.h>

/* M1.9 uses byte offsets only. One writer, two outstanding reservations at most. */
#define ROOT_BYTES UINT64_C(4294967296)
#define HELD UINT64_C(536870912)
#define CONTROL UINT64_C(134217728)
#define BASE (HELD + CONTROL)
#define CEILING (ROOT_BYTES - HELD)

enum { RESERVED, LIVE, WAITING, DRAINED };
enum { BROKEN = -1, OK, NO_SPACE, OVER_CAP, INVALID };

struct command { uint64_t op, owner, epoch, x; };
struct entry {
    struct cf_span span;
    uint64_t owner, epoch, phase, view;
};
struct pool {
    uint64_t epoch, cap, count;
    struct cf_span available;
    struct entry stack[2];
};

_Static_assert(__STDC_VERSION__ == 201710L && CHAR_BIT == 8, "C17 byte model");
_Static_assert(sizeof(struct cf_plan) == 48 && sizeof(struct pool) == 136,
               "padding-free range and pool snapshots");

static int read_row(struct command *a)
{
    uint64_t v[4] = {0};
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 4; ++i) {
        if (c < '0' || c > '9') return -1;
        do {
            const uint64_t digit = (uint64_t)(c - '0');
            if (v[i] > (UINT64_MAX - digit) / 10u) return -1;
            v[i] = 10u * v[i] + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        if (i < 3) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    if (ferror(stdin) || (c != '\n' && c != EOF)) return -1;
    *a = (struct command){v[0], v[1], v[2], v[3]};
    return 1;
}

/* At alignment one the earliest possible start is always the lower endpoint. */
static int cut(struct cf_span s, uint64_t n, struct cf_plan *p)
{
    const struct cf_plan before = {{11, 12}, {13, 14}, {15, 16}};
    *p = before;
    const uint32_t ok = cf_carve(s, n, 1, p);
    if (!n || n > s.hi - s.lo)
        return !ok && !memcmp(p, &before, sizeof before) ? NO_SPACE : BROKEN;
    if (ok != 1 || p->left.lo != s.lo || p->left.hi != s.lo ||
        p->body.lo != s.lo || p->body.hi != s.lo + n ||
        p->right.lo != s.lo + n || p->right.hi != s.hi) return BROKEN;
    return OK;
}

/* The free suffix can be [ROOT_BYTES, ROOT_BYTES) after an exact fit. */
static int release(struct pool *s, struct entry *top, uint64_t keep)
{
    struct cf_span part = top->span;
    struct cf_plan p;
    if (keep) {
        const int result = cut(part, keep, &p);
        if (result != OK) return result == NO_SPACE ? INVALID : BROKEN;
        part = p.right;
    }
    struct cf_span joined = {17, 18};
    if (part.hi != s->available.lo || cf_merge(part, s->available, &joined) != 1 ||
        joined.lo != part.lo || joined.hi != ROOT_BYTES) return BROKEN;
    s->available = joined;
    if (keep) {
        top->span = p.body;
        top->phase = WAITING;
    } else {
        *top = (struct entry){0};
        --s->count;
    }
    return OK;
}

static int step(struct pool *s, struct command a)
{
    if (a.op == 0) return !a.owner && a.epoch == s->epoch && !a.x ? OK : INVALID;
    if (a.op == 8) {
        if (a.owner || s->epoch == UINT64_MAX || a.epoch != s->epoch + 1u ||
            a.x < CONTROL || a.x > CEILING) return INVALID;
        s->epoch = a.epoch;
        s->cap = a.x;
        return OK;
    }
    if (a.op == 1) {
        if (a.epoch != s->epoch || (a.owner != 1 && a.owner != 2) || !a.x) return INVALID;
        struct cf_plan p;
        const int result = cut(s->available, a.x, &p);
        if (result != OK) return result;
        /* The end of the new reservation already counts every preceding byte. */
        if (p.body.hi - HELD > s->cap) return OVER_CAP;
        if (s->count >= 2) return BROKEN;
        s->stack[s->count++] = (struct entry){p.body, a.owner, a.epoch, RESERVED, 0};
        s->available = p.right;
        return OK;
    }
    if (!s->count) return INVALID;
    struct entry *top = &s->stack[s->count - 1u];
    if (a.owner != top->owner || a.epoch != top->epoch) return INVALID;
    if (a.op == 3 && top->phase == RESERVED) return release(s, top, a.x);
    if (a.x) return INVALID;
    if (a.op == 2 && top->phase == RESERVED && !top->view) top->phase = LIVE;
    else if (a.op == 3 && top->phase == LIVE) top->phase = WAITING;
    else if (a.op == 4 && top->phase == WAITING && !top->view) top->phase = DRAINED;
    else if (a.op == 5 && top->phase == DRAINED && !top->view) return release(s, top, 0);
    else if (a.op == 6 && top->phase == LIVE && !top->view) top->view = 1;
    else if (a.op == 7 && (top->phase == LIVE || top->phase == WAITING) && top->view)
        top->view = 0;
    else return INVALID;
    return OK;
}

/* Walk upwards from the fixed control region. Charge each physical span once,
 * deriving the commitment independently of the endpoint used at admission. */
static int report(const struct pool *s, unsigned row, int reason)
{
    uint64_t totals[4] = {0, CONTROL, 0, 0};
    uint64_t cursor = BASE, old = 0, views = 0;
    if (!s->epoch || s->cap < CONTROL || s->cap > CEILING || s->count > 2) return 0;
    for (uint64_t i = 0; i < s->count; ++i) {
        const struct entry e = s->stack[i];
        if (e.span.lo != cursor || e.span.hi <= cursor || e.span.hi > ROOT_BYTES ||
            !e.epoch || e.epoch > s->epoch || (e.owner != 1 && e.owner != 2) ||
            e.phase > DRAINED || e.view > 1 ||
            (e.view && e.phase != LIVE && e.phase != WAITING)) return 0;
        const uint64_t bytes = e.span.hi - cursor;
        totals[e.phase] += bytes;
        if (e.epoch < s->epoch) old += bytes;
        views += e.view;
        cursor = e.span.hi;
    }
    if (cursor != s->available.lo || s->available.hi != ROOT_BYTES) return 0;
    const uint64_t available = ROOT_BYTES - cursor;
    const uint64_t draining = totals[WAITING] + totals[DRAINED];
    const uint64_t committed = totals[RESERVED] + totals[LIVE] + draining;
    const uint64_t excess = committed > s->cap ? committed - s->cap : 0;
    if (available + HELD + committed != ROOT_BYTES ||
        views != (uint64_t)(row >= 24 && row <= 31)) return 0;
    if (row >= 26 && row <= 34) {
        if (old != UINT64_C(2147483648) || excess != UINT64_C(1073741824)) return 0;
    } else if (old || excess) return 0;
    if (row == 17 && available != 1) return 0;
    if ((row == 14 || row == 18 || row == 45) && available) return 0;
    if (row == 40 && (draining != 1 || totals[RESERVED] != UINT64_C(1073741823) ||
                      committed != s->cap)) return 0;
    return printf("%d %d %" PRIu64 " %" PRIu64 " %" PRIu64 " %" PRIu64
                  " %" PRIu64 " %" PRIu64 " %" PRIu64 " 0 0 %" PRIu64
                  " %" PRIu64 " %" PRIu64 " %" PRIu64 "\n",
                  reason == OK, reason, s->epoch, s->cap, available, HELD,
                  totals[RESERVED], totals[LIVE], draining, committed, excess, old, views) > 0;
}

int main(void)
{
    struct pool s = {.epoch = 1, .cap = CEILING, .available = {BASE, ROOT_BYTES}};
    unsigned counts[4] = {0};
    for (unsigned row = 1; row <= 47; ++row) {
        struct command a;
        if (read_row(&a) != (row <= 46 ? 1 : 0)) {
            fprintf(stderr, "invalid input at row %u\n", row);
            return 2;
        }
        if (row == 47) break;
        const struct pool before = s;
        const int reason = step(&s, a);
        if (reason < OK || reason > INVALID ||
            ((reason != OK || a.op == 0) && memcmp(&before, &s, sizeof s)) ||
            !report(&s, row, reason)) {
            fprintf(stderr, "invalid transition or write failure at row %u\n", row);
            return 1;
        }
        ++counts[reason];
    }
    if (s.epoch != 3 || s.cap != CEILING || s.count || s.available.lo != BASE ||
        counts[OK] != 30 || counts[NO_SPACE] != 4 || counts[OVER_CAP] != 4 ||
        counts[INVALID] != 8) {
        fputs("unsettled pool or unexpected rejection counts\n", stderr);
        return 1;
    }
    return fflush(stdout) == EOF ? 1 : 0;
}
