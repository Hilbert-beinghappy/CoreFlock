// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_cell.h"
#include "cf_use.h"

#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

_Static_assert(__STDC_VERSION__ == 201710L && CHAR_BIT == 8, "C17 byte model");
_Static_assert(sizeof(struct cf_slot) == 16 && _Alignof(struct cf_slot) == 4 &&
               offsetof(struct cf_slot, phase) == 0 && offsetof(struct cf_slot, gen) == 4 &&
               offsetof(struct cf_slot, seq) == 8 && offsetof(struct cf_slot, used) == 12,
               "slot ABI");
_Static_assert(sizeof(struct cf_payload) == 4 && _Alignof(struct cf_payload) == 1 &&
               offsetof(struct cf_payload, b0) == 0 && offsetof(struct cf_payload, b1) == 1 &&
               offsetof(struct cf_payload, b2) == 2 && offsetof(struct cf_payload, b3) == 3,
               "payload ABI");
_Static_assert(sizeof(struct cf_cell[2]) == 48 && _Alignof(struct cf_cell) == 4 &&
               offsetof(struct cf_cell, slot) == 0 && offsetof(struct cf_cell, payload) == 16 &&
               offsetof(struct cf_cell, wiped) == 20 &&
               sizeof(struct cf_cell) + offsetof(struct cf_cell, payload) == 40,
               "two cells, data at [16,20) and [40,44)");

struct input {
    uint32_t slot, op;
    struct cf_request e;
    uint32_t owner, revision;
};

static int read_row(struct input *a)
{
    uint32_t v[9] = {0};
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 9; ++i) {
        if (c < '0' || c > '9') return -1;
        do {
            const uint32_t digit = (uint32_t)(c - '0');
            if (v[i] > (UINT32_MAX - digit) / 10u) return -1;
            v[i] = 10u * v[i] + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        if (i < 8) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    if (ferror(stdin) || (c != '\n' && c != EOF)) return -1;
    *a = (struct input){v[0], v[1], {v[2], v[3], v[4], v[5], v[6]}, v[7], v[8]};
    return 1;
}

/* The fixture's independent allocation register. */
struct policy { uint32_t owner, revision, length; };

static struct policy lookup(uint32_t i, uint32_t g, uint32_t t)
{
    if (i == 0 && g == 1) return (struct policy){1, t < 20 ? 1u : 2u, 3};
    if (i == 0 && g == 2) return (struct policy){2, t < 40 ? 1u : 2u, 4};
    if (i == 1 && g == 1) return (struct policy){3, 1, 4};
    return (struct policy){0};
}

static uint32_t act(struct cf_cell *c, struct input a, uint32_t t, uint32_t *readback)
{
    const struct cf_slot s = c->slot;
    const int reserve = a.op == CF_CONTROL && a.e.kind == CF_RESERVE;
    if (reserve && s.gen == UINT32_MAX) return 0;
    const struct policy p = lookup(a.slot, reserve ? s.gen + 1u : s.gen, t);
    if (a.op == 2) {
        if (a.e.index != t) return 0;
        const struct cf_evidence e = {a.slot, a.owner, a.e.gen, a.revision,
            lookup(a.slot, a.e.gen, t).length, a.e.value, a.e.seq, a.e.kind};
        const uint32_t code = cf_use(s, a.slot, p.owner, p.revision, t, e);
        if (code == CF_END_USE || code == CF_UNKNOWN_USE) {
            const struct cf_request control = {code, s.gen, s.seq, 0, 0};
            if (cf_cell_step(c, CF_CONTROL, control, readback) != 1) return UINT32_MAX;
        }
        return code;
    }
    if (!p.owner || a.owner != p.owner || a.revision != p.revision ||
        (reserve && a.e.value != p.length)) return 0;
    const int user = reserve ||
        (a.op == CF_CONTROL && (a.e.kind == CF_ACQUIRED || a.e.kind == CF_BORROW)) ||
        (a.op == CF_DATA && (a.e.kind == CF_READ || a.e.kind == CF_WRITE));
    if (user && (p.revision != 1 || (a.slot != 0 && t >= 50))) return 0;
    return cf_cell_step(c, a.op, a.e, readback);
}

/* Track logical data and available bytes by accepted events, independently
 * of the observed physical data and phase buckets. Never restore a cell. */
struct audit { unsigned char data[8]; unsigned available; };

static int check(struct audit *b, struct input a, uint32_t t, uint32_t code, uint32_t value,
                 const struct cf_cell *old, const struct cf_cell *now)
{
    if (!code) return value == UINT32_MAX && !memcmp(old, now, sizeof *old);
    const struct cf_slot s = old->slot, n = now->slot;
    const struct policy owner = lookup(a.slot, n.gen, t);
    if (!owner.owner || owner.owner != a.owner || owner.revision != a.revision ||
        n.gen != a.e.gen) return 0;
    if (a.op == 2) {
        if (value != UINT32_MAX || s.gen != n.gen || s.seq != n.seq || s.used != n.used ||
            (s.phase != CF_BUSY && s.phase != CF_LIVE)) return 0;
        if (code == CF_KEEP) return !memcmp(old, now, sizeof *old);
        if (code == CF_END_USE) return n.phase == (s.phase == CF_BUSY ? CF_WAIT : CF_DRAIN);
        return code == CF_UNKNOWN_USE && n.phase == CF_ISOLATED;
    }
    if (code != 1 || n.seq != a.e.seq) return 0;
    if (a.op == CF_CONTROL) {
        if (value != UINT32_MAX || now->wiped) return 0;
        if (a.e.kind == CF_RESERVE) {
            if (s.phase != CF_FREE || n.phase != CF_RESERVED || s.gen == UINT32_MAX ||
                n.gen != s.gen + 1u || n.seq || b->available < 4) return 0;
            b->available -= 4;
            return n.used == a.e.value;
        }
        if (n.gen != s.gen) return 0;
        if (a.e.kind == CF_BORROW) return s.seq < UINT32_MAX && n.seq == s.seq + 1u;
        if (n.seq != s.seq) return 0;
        if (a.e.kind == CF_CLEARED || a.e.kind == CF_EMPTY) {
            if (a.e.kind == CF_CLEARED && (s.phase != CF_DRAIN || !old->wiped)) return 0;
            if (n.phase != CF_FREE || b->available > 4) return 0;
            b->available += 4;
        }
        return 1;
    }
    if (a.op != CF_DATA || memcmp(&s, &n, sizeof s)) return 0;
    unsigned char *data = &b->data[4u * a.slot];
    if (a.e.kind == CF_WIPE) {
        if (s.phase != CF_DRAIN || !now->wiped || value != UINT32_MAX) return 0;
        memset(data, 0, 4);
        return 1;
    }
    if (s.phase != CF_BUSY || a.e.index >= s.used || a.e.index >= 4) return 0;
    if (a.e.kind == CF_READ) return value == data[a.e.index];
    if (a.e.kind != CF_WRITE || a.e.value > UINT8_MAX || value != UINT32_MAX) return 0;
    data[a.e.index] = (unsigned char)a.e.value;
    return 1;
}

static int replay(struct cf_cell cells[2], struct audit *b, struct input a, uint32_t t)
{
    static const unsigned bucket[] = {0, 1, 2, 2, 3, 3, 4};
    unsigned bytes[5] = {0};
    uint32_t code = 0, value = UINT32_MAX;
    if (a.slot < 2) {
        const uint32_t other = 1u - a.slot;
        const struct cf_cell old = cells[a.slot], neighbor = cells[other];
        code = act(&cells[a.slot], a, t, &value);
        if (memcmp(&neighbor, &cells[other], sizeof neighbor) ||
            !check(b, a, t, code, value, &old, &cells[a.slot])) return 0;
    }
    for (uint32_t i = 0; i < 2; ++i) {
        const struct cf_slot s = cells[i].slot;
        const struct cf_payload zero = {0};
        if (s.phase > 6 || (s.phase == CF_FREE) != (s.used == 0) ||
            (s.used && s.used != lookup(i, s.gen, t).length) ||
            cells[i].wiped > 1 || (cells[i].wiped && s.phase != CF_DRAIN) ||
            ((s.phase <= CF_RESERVED || cells[i].wiped) &&
             memcmp(&cells[i].payload, &zero, sizeof zero)) ||
            memcmp(&cells[i].payload, &b->data[4u * i], 4)) return 0;
        bytes[bucket[s.phase]] += 4;
    }
    const unsigned sum = bytes[0] + bytes[1] + bytes[2] + bytes[3] + bytes[4];
    if (b->available != bytes[0] || sum != 8 || 40u + sum != sizeof(struct cf_cell[2])) return 0;
    if (printf("%" PRIu32 " %" PRIu32, code, value) < 0) return 0;
    for (size_t i = 0; i < 2; ++i) {
        const struct cf_slot s = cells[i].slot;
        const struct cf_payload p = cells[i].payload;
        if (printf(" %" PRIu32 " %" PRIu32 " %" PRIu32 " %" PRIu32
                   " %u %u %u %u %" PRIu32, s.phase, s.gen, s.seq, s.used,
                   (unsigned)p.b0, (unsigned)p.b1, (unsigned)p.b2, (unsigned)p.b3,
                   cells[i].wiped) < 0) return 0;
    }
    return printf(" %u %u %u %u %u\n", bytes[0], bytes[1], bytes[2], bytes[3], bytes[4]) > 0;
}

int main(void)
{
    struct cf_cell cells[2] = {0};
    struct audit b = {.available = 8};
    struct input a;
    for (uint32_t t = 1; t <= 54; ++t) {
        if (read_row(&a) != (t <= 53 ? 1 : 0)) {
            fprintf(stderr, "invalid input at row %" PRIu32 "\n", t);
            return 2;
        }
        if (t <= 53 && !replay(cells, &b, a, t)) {
            fprintf(stderr, "invalid transition or write failure at row %" PRIu32 "\n", t);
            return 1;
        }
    }
    if (b.available != 8 || cells[0].slot.gen != 2 || cells[0].slot.seq != 1 ||
        cells[1].slot.gen != 1 || cells[1].slot.seq != 2) {
        fputs("unsettled pool\n", stderr);
        return 1;
    }
    return fflush(stdout) == EOF ? 1 : 0;
}
