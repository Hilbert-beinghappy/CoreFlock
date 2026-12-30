#include "cf_cell.h"

#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

_Static_assert(__STDC_VERSION__ == 201710L && CHAR_BIT == 8, "C17 byte model");
_Static_assert(sizeof(struct cf_cell) == 24 && _Alignof(struct cf_cell) == 4 &&
               offsetof(struct cf_cell, slot) == 0 && offsetof(struct cf_cell, payload) == 16 &&
               offsetof(struct cf_cell, wiped) == 20, "cell ABI");
_Static_assert(sizeof(struct cf_slot) == 16 && offsetof(struct cf_slot, phase) == 0 &&
               offsetof(struct cf_slot, gen) == 4 && offsetof(struct cf_slot, seq) == 8 &&
               offsetof(struct cf_slot, used) == 12, "slot ABI");
_Static_assert(sizeof(struct cf_payload) == 4 && offsetof(struct cf_payload, b0) == 0 &&
               offsetof(struct cf_payload, b1) == 1 && offsetof(struct cf_payload, b2) == 2 &&
               offsetof(struct cf_payload, b3) == 3, "payload ABI");
_Static_assert(sizeof(struct cf_request) == 20 && offsetof(struct cf_request, kind) == 0 &&
               offsetof(struct cf_request, gen) == 4 && offsetof(struct cf_request, seq) == 8 &&
               offsetof(struct cf_request, index) == 12 && offsetof(struct cf_request, value) == 16,
               "request ABI");

static int read_row(uint32_t row[7])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 7; ++i) {
        uint32_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint32_t digit = (uint32_t)(c - '0');
            if (value > (UINT32_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 6) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    return !ferror(stdin) && (c == '\n' || c == EOF) ? 1 : -1;
}

/* Check the event-based balance against the two observed phase charges. */
static int balanced(const struct cf_cell c[2], unsigned available)
{
    static const unsigned bucket[] = {0, 1, 2, 2, 3, 3, 4};
    const struct cf_payload zero = {0};
    unsigned bytes[5] = {0};
    for (size_t i = 0; i < 2; ++i) {
        const struct cf_slot s = c[i].slot;
        if (s.phase > 6 || s.used > 4 || (s.phase == 0) != (s.used == 0) ||
            (s.phase != 0 && s.gen == 0) || c[i].wiped > 1 ||
            (c[i].wiped && s.phase != 4)) return 0;
        if ((s.phase < 2 || c[i].wiped) && memcmp(&c[i].payload, &zero, sizeof zero)) return 0;
        bytes[bucket[s.phase]] += 4;
    }
    return available == bytes[0] && available + bytes[1] + bytes[2] + bytes[3] + bytes[4] == 8;
}

/* Independent transition table from M1.1. Neither delegated function is an oracle. */
static uint32_t control(struct cf_cell *t, struct cf_request e, unsigned *available)
{
    static const struct { uint32_t from, action, to; } edges[] = {
        {0,0,1}, {1,1,2}, {1,2,0}, {1,3,4}, {2,4,3}, {3,5,2}, {5,5,4},
        {1,6,6}, {2,6,4}, {3,6,5}, {1,7,6}, {2,7,6}, {3,7,6}, {4,7,6},
        {5,7,6}, {4,8,0}, {6,9,4}
    };
    struct cf_slot *s = &t->slot;
    if (e.index != 0 || (e.kind == 8 && !t->wiped)) return 0;
    for (size_t j = 0; j < sizeof edges / sizeof edges[0]; ++j) {
        if (edges[j].from != s->phase || edges[j].action != e.kind) continue;
        if (e.kind == 0) {
            if (s->gen == UINT32_MAX || e.gen != s->gen + 1u || e.seq != 0 ||
                e.value == 0 || e.value > 4 || *available < 4) return 0;
            *available -= 4;
            s->used = e.value;
        } else {
            if (s->gen != e.gen || e.value != 0) return 0;
            if (e.kind == 4) {
                if (s->seq == UINT32_MAX || e.seq != s->seq + 1u) return 0;
            } else if (s->seq != e.seq) return 0;
            if (e.kind == 2 || e.kind == 8) {
                *available += 4;
                s->used = 0;
            }
        }
        s->phase = edges[j].to;
        s->gen = e.gen;
        s->seq = e.seq;
        t->wiped = 0;
        return 1;
    }
    return 0;
}

static uint32_t data(struct cf_cell *t, struct cf_request e, uint32_t *readback)
{
    if (e.gen != t->slot.gen || e.seq != t->slot.seq) return 0;
    if (e.kind == 2) {
        if (t->slot.phase != 4 || e.index || e.value) return 0;
        memset(&t->payload, 0, sizeof t->payload);
        t->wiped = 1;
        return 1;
    }
    if (t->slot.phase != 3 || e.index >= t->slot.used || e.index >= 4) return 0;
    unsigned char *bytes = (unsigned char *)&t->payload;
    if (e.kind == 0 && e.value == 0) *readback = bytes[e.index];
    else if (e.kind == 1 && e.value <= UINT8_MAX) bytes[e.index] = (unsigned char)e.value;
    else return 0;
    return 1;
}

static int apply(struct cf_cell c[2], unsigned *available, const uint32_t row[7],
                 uint32_t *ok, uint32_t *readback)
{
    const uint32_t i = row[0], op = row[1];
    const struct cf_request e = {row[2], row[3], row[4], row[5], row[6]};
    struct cf_cell expected[2] = {c[0], c[1]};
    uint32_t predicted = 0, value = UINT32_MAX;
    *ok = 0;
    *readback = UINT32_MAX;
    if (i < 2) {
        if (op == 0) predicted = control(&expected[i], e, available);
        if (op == 1) predicted = data(&expected[i], e, &value);
        *ok = cf_cell_step(&c[i], op, e, readback);
    }
    return *ok == predicted && *readback == value && !memcmp(c, expected, sizeof expected) &&
           balanced(c, *available);
}

/* Seed dirty padding, lose a receipt, then reborrow the same slot. The adjacent
 * busy slot stays charged, including while the first slot is quarantined. */
static int check_recovery(void)
{
    struct cf_cell c[2] = {
        {{4,1,1,1}, {17,18,19,20}, 0},
        {{3,2,1,4}, {41,42,43,44}, 0}
    };
    unsigned available = 0;
    static const uint32_t trace[][10] = {
        /* slot op kind gen seq index value   ok readback free */
        {0,0,8,1,1,0,0,   0,UINT32_MAX,0},
        {0,1,2,1,1,0,0,   1,UINT32_MAX,0},
        {0,0,7,1,1,0,0,   1,UINT32_MAX,0},
        {0,1,2,1,1,0,0,   0,UINT32_MAX,0},
        {0,0,9,1,1,0,0,   1,UINT32_MAX,0},
        {0,0,8,1,1,0,0,   0,UINT32_MAX,0},
        {0,1,2,1,1,0,0,   1,UINT32_MAX,0},
        {0,0,8,1,1,0,0,   1,UINT32_MAX,4},
        {0,0,8,1,1,0,0,   0,UINT32_MAX,4},
        {0,0,0,2,0,0,4,   1,UINT32_MAX,0},
        {0,0,1,2,0,0,0,   1,UINT32_MAX,0},
        {0,0,4,2,1,0,0,   1,UINT32_MAX,0},
        {0,1,1,1,1,3,255, 0,UINT32_MAX,0},
        {0,1,0,2,1,3,0,   1,0,0},
        {0,1,1,2,1,3,255, 1,UINT32_MAX,0},
        {0,1,0,2,1,3,0,   1,255,0},
        {1,1,0,2,1,3,0,   1,44,0}
    };
    for (size_t j = 0; j < sizeof trace / sizeof trace[0]; ++j) {
        uint32_t ok, readback;
        if (!apply(c, &available, trace[j], &ok, &readback) || ok != trace[j][7] ||
            readback != trace[j][8] || available != trace[j][9]) return 0;
    }
    return 1;
}

static int replay(struct cf_cell c[2], unsigned *available, const uint32_t row[7])
{
    uint32_t ok, readback;
    if (!apply(c, available, row, &ok, &readback)) return 0;
    if (printf("%" PRIu32 " %" PRIu32, ok, readback) < 0) return 0;
    for (size_t i = 0; i < 2; ++i) {
        const struct cf_slot s = c[i].slot;
        const struct cf_payload d = c[i].payload;
        if (printf(" %" PRIu32 " %" PRIu32 " %" PRIu32 " %" PRIu32
                   " %u %u %u %u %" PRIu32, s.phase, s.gen, s.seq, s.used,
                   (unsigned)d.b0, (unsigned)d.b1, (unsigned)d.b2, (unsigned)d.b3,
                   c[i].wiped) < 0) return 0;
    }
    return putchar('\n') != EOF;
}

int main(void)
{
    struct cf_cell c[2] = {0};
    unsigned available = 8;
    uint32_t row[7];
    size_t count = 0;
    int status;
    if (!check_recovery()) {
        fputs("cell recovery or isolation check failed\n", stderr);
        return 1;
    }
    while ((status = read_row(row)) == 1) {
        ++count;
        if (!replay(c, &available, row)) {
            fprintf(stderr, "invalid transition or write failure at row %zu\n", count);
            return 1;
        }
    }
    if (status < 0 || count == 0) {
        fprintf(stderr, "invalid input at row %zu\n", count + 1);
        return 2;
    }
    return fflush(stdout) == EOF ? 1 : 0;
}
