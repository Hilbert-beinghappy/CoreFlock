// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_bytes.h"
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX, "32-bit events");
_Static_assert(sizeof(struct cf_payload) == 4, "four byte slots");
struct pool {
    unsigned boot, id, phase, frozen, rev;
    struct cf_payload data[6];
    unsigned gen[6];
};

static unsigned word(struct cf_payload p)
{
    return p.b0 | ((unsigned)p.b1 << 8) | ((unsigned)p.b2 << 16) | ((unsigned)p.b3 << 24);
}

/* Use the tested byte kernel under the fixture's exclusive synthetic lease. */
static void transfer(struct pool *s, unsigned dst, unsigned src, unsigned lo, unsigned hi)
{
    const struct cf_slot from = {CF_BUSY, s->gen[src], s->id, 4};
    const struct cf_slot to = {CF_BUSY, s->gen[dst], s->id, 4};
    for (unsigned i = lo; i < hi; ++i) {
        unsigned x = 0, dummy = 0;
        if (!cf_access(from, &s->data[src], CF_READ, from.gen, s->id, i, 0, &x) ||
            !cf_access(to, &s->data[dst], CF_WRITE, to.gen, s->id, i, x, &dummy)) abort();
    }
}

static void erase(struct pool *s, unsigned slot)
{
    const struct cf_slot d = {CF_DRAIN, s->gen[slot], s->id, 4};
    unsigned dummy = 0;
    if (!cf_access(d, &s->data[slot], CF_WIPE, d.gen, s->id, 0, 0, &dummy)) abort();
}

static unsigned apply(struct pool *s, unsigned op, unsigned boot, unsigned id, unsigned proof)
{
    const unsigned p = s->phase, a = s->rev ? 2u : 0u, b = a+3u;
    const unsigned ta = 2u-a, tb = ta+3u;
    if (s->frozen || proof != 1 || boot != s->boot) return 0;
    if (op == 1) {
        if (p || s->id == UINT_MAX || id != s->id+1u || s->gen[ta] == UINT_MAX) return 0;
        s->id = id;
        ++s->gen[ta];
        s->phase = 1;
    } else if (id != s->id) {
        return 0;
    } else if (op >= 2 && op <= 9 && p == op-1u) {
        switch (op) {
        case 2:
            if (s->gen[tb] == UINT_MAX) return 0;
            ++s->gen[tb];
            break;
        case 3: transfer(s, ta, b, 0, 2); break;
        case 4: transfer(s, ta, b, 2, 4); break;
        case 5: transfer(s, tb, a, 0, 4); break;
        case 8:
            if (word(s->data[ta]) != word(s->data[b]) ||
                word(s->data[tb]) != word(s->data[a])) return 0;
            s->rev ^= 1u;
            break;
        default: break;
        }
        s->phase = op;
    } else if (op == 10 && (p == 9 || (p >= 11 && p <= 15))) {
        s->phase = p == 9 ? 10u : p+10u;
    } else if (op == 11 && (p == 10 || (p >= 21 && p <= 25))) {
        erase(s, ta);
        if (p != 21) erase(s, tb);
        s->phase = 0;
    } else if (op == 12 && p >= 1 && p <= 5) {
        s->phase = p+10u;
    } else if (op == 14 && s->boot != UINT_MAX) {
        ++s->boot;
        s->frozen = 1;
    } else if ((op == 13 && p >= 6 && p <= 9) || (op == 15 && !p)) {
        return 2;
    } else {
        return 0;
    }
    return 1;
}

#ifndef SWAP_CHECK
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
    return 1;
}

static void bill(unsigned p, unsigned frozen, unsigned side)
{
    unsigned bytes[5] = {0};
    if (frozen) bytes[4] = 12;
    else {
        bytes[2] = 8;
        if (!p || (side && (p == 1 || p == 11 || p == 21))) bytes[0] = 4;
        else if (p < 8) bytes[1] = 4;
        else if (side && p == 8) bytes[2] += 4;
        else bytes[3] = 4;
    }
    for (unsigned i = 0; i < 5; ++i) printf(" %u", bytes[i]);
}

static void report(const struct pool *s, unsigned r)
{
    const unsigned p = s->phase;
    const unsigned flight = p == 2 || p == 3 || p == 12 || p == 13 ? 3u :
                            p == 4 || p == 14 ? 2u : 0u;
    if (word(s->data[s->rev ? 5 : 0]) != 16909060 ||
        word(s->data[s->rev ? 2 : 3]) != 555885348) abort();
    printf("%u %u %u %u %u %u %u %u %d %d", r, s->boot, s->id, p, s->frozen, flight,
           s->rev ? 5u : 0u, s->rev ? 2u : 3u, p >= 4 && p <= 7, p >= 5 && p <= 7);
    for (unsigned i = 0; i < 6; ++i) printf(" %u", word(s->data[i]));
    printf(" %u %u %u %u", s->gen[0], s->gen[2], s->gen[3], s->gen[5]);
    bill(p, s->frozen, 0);
    bill(p, s->frozen, 1);
    printf(" %d %d\n", p || s->frozen, !s->frozen && p >= 8 && p <= 10);
}

int main(int argc, char **argv)
{
    struct pool s = {.boot=1, .gen={1,1,0,1,1,0},
        .data={{4,3,2,1},{20,19,18,17},{0},{36,35,34,33},{52,51,50,49},{0}}};
    const int probe = argc == 2 && !strcmp(argv[1], "probe");
    if (!probe && argc != 1) return 2;
    for (unsigned n = 1; ; ++n) {
        unsigned row[4];
        const int rc = read_row(row);
        if (!rc) break;
        if (rc < 0) {
            fprintf(stderr, "invalid input at row %u\n", n);
            return 2;
        }
        if (probe) {
            if (s.id > UINT_MAX-2u) return 2;
            for (unsigned op = 0; op <= 16; ++op) {
                for (unsigned fault = 0; fault < 4; ++fault) {
                    struct pool t = s;
                    const unsigned id = s.id + (op == 1 ? 1u : 0u) + (fault == 2 ? 1u : 0u);
                    const unsigned r = apply(&t, op, fault == 1 ? 0 : s.boot, id, fault == 3 ? 0 : 1);
                    report(&t, r);
                }
            }
        }
        const unsigned result = apply(&s, row[0], row[1], row[2], row[3]);
        if (!probe) report(&s, result);
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
#endif
