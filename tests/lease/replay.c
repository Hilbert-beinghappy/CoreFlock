#include "cf_lease.h"

#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

_Static_assert(__STDC_VERSION__ == 201710L && CHAR_BIT == 8, "C17 byte model");
_Static_assert(sizeof(struct cf_slot) == 16 && offsetof(struct cf_slot, phase) == 0 &&
               offsetof(struct cf_slot, gen) == 4 && offsetof(struct cf_slot, seq) == 8 &&
               offsetof(struct cf_slot, used) == 12, "slot ABI");
_Static_assert(sizeof(struct cf_lease) == 24 && offsetof(struct cf_lease, mode) == 0 &&
               offsetof(struct cf_lease, boot) == 4 && offsetof(struct cf_lease, slot) == 8,
               "lease ABI");
_Static_assert(sizeof(struct cf_notice) == 16 && offsetof(struct cf_notice, kind) == 0 &&
               offsetof(struct cf_notice, boot) == 4 && offsetof(struct cf_notice, gen) == 8 &&
               offsetof(struct cf_notice, evidence) == 12, "notice ABI");

/* Unknown actions are valid input. The lease must reject them unchanged. */
static int read_row(uint32_t row[4])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 4; ++i) {
        uint32_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint32_t digit = (uint32_t)(c - '0');
            if (value > (UINT32_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 3) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    return !ferror(stdin) && (c == '\n' || c == EOF) ? 1 : -1;
}

static int expect(struct cf_lease *s, struct cf_notice e, uint32_t ok, struct cf_lease after)
{
    return cf_lease_step(s, e) == ok && memcmp(s, &after, sizeof after) == 0;
}

/* At the last boot, isolate twice and clear both sides of the commit boundary. */
static int limits_ok(void)
{
    const uint32_t top = UINT32_MAX;
    for (unsigned committed = 0; committed < 2; ++committed) {
        struct cf_lease s = {committed ? 5u : 3u, top - 1u, {committed ? 2u : 3u, 1, 1, 4}};
        const struct cf_lease isolated = {committed ? 9u : 7u, top, {6, 1, 1, 4}};
        const struct cf_lease drained = {committed ? 10u : 8u, top, {4, 1, 1, 4}};
        const struct cf_lease closed = {committed ? 11u : 12u, top, {0, 1, 1, 0}};
        if (!expect(&s, (struct cf_notice){9, top - 1u, 1, 1}, 1, isolated) ||
            !expect(&s, (struct cf_notice){9, top, 1, 1}, 0, isolated) ||
            !expect(&s, (struct cf_notice){7, top - 1u, 1, 1}, 0, isolated) ||
            !expect(&s, (struct cf_notice){7, top, 0, 1}, 0, isolated) ||
            !expect(&s, (struct cf_notice){7, top, 1, 2}, 0, isolated) ||
            !expect(&s, (struct cf_notice){7, top, 1, 1}, 1, drained) ||
            !expect(&s, (struct cf_notice){6, top, 1, 1}, 1, isolated) ||
            !expect(&s, (struct cf_notice){8, top, 1, 1}, 0, isolated) ||
            !expect(&s, (struct cf_notice){7, top, 1, 0}, 0, isolated) ||
            !expect(&s, (struct cf_notice){7, top, 1, 1}, 1, drained) ||
            !expect(&s, (struct cf_notice){8, top, 1, 0}, 0, drained) ||
            !expect(&s, (struct cf_notice){8, top, 1, 1}, 1, closed) ||
            !expect(&s, (struct cf_notice){9, top, 1, 1}, 0, closed) ||
            !expect(&s, (struct cf_notice){10, top, 1, 1}, 0, closed) ||
            !expect(&s, (struct cf_notice){0, top, 1, 1}, 0, closed)) return 0;
    }
    struct cf_lease s = {0, 1, {0, top - 1u, 1, 0}};
    const struct cf_lease reserved = {1, 1, {1, top, 0, 4}};
    const struct cf_lease exhausted = {0, 1, {0, top, 0, 0}};
    return expect(&s, (struct cf_notice){0, 1, top - 1u, 1}, 1, reserved) &&
           expect(&s, (struct cf_notice){11, 1, top, 1}, 1, exhausted) &&
           expect(&s, (struct cf_notice){0, 1, top, 1}, 0, exhausted);
}

static int replay(struct cf_lease *s, const uint32_t row[4])
{
    static const struct { unsigned phase, writer, original; } modes[] = {
        {0, 1, 1}, {1, 0, 1}, {2, 0, 1}, {3, 0, 1}, {2, 0, 1}, {2, 2, 0},
        {5, 0, 1}, {6, 0, 1}, {4, 0, 1}, {6, 0, 0}, {4, 0, 0}, {0, 0, 0}, {0, 0, 1}
    };
    static const unsigned bucket[] = {0, 1, 2, 2, 3, 3, 4};
    unsigned bytes[5] = {0};
    const struct cf_lease before = *s;
    const struct cf_notice e = {row[0], row[1], row[2], row[3]};
    const uint32_t ok = cf_lease_step(s, e);
    const uint32_t m = s->mode;
    const struct cf_slot b = s->slot;
    if (ok > 1 || (ok == 0) != (memcmp(s, &before, sizeof before) == 0) ||
        m > 12 || s->boot == 0 || (s->boot == UINT32_MAX && m < 7) ||
        b.phase != modes[m].phase || b.used != (b.phase == 0 ? 0u : 4u) ||
        (b.phase != 0 && b.gen == 0) || b.seq > 1 ||
        ((m == 1 || m == 2) && b.seq != 0) ||
        (((m >= 3 && m <= 6) || (m >= 9 && m <= 11)) && b.seq != 1)) return 0;
    if (ok) {
        if (e.kind > 12 || e.evidence != 1 || e.boot != before.boot || e.gen != before.slot.gen ||
            (e.boot == UINT32_MAX && (e.kind < 5 || e.kind > 8)) ||
            s->boot != (uint64_t)e.boot + (e.kind == 9 ? 1u : 0u) ||
            b.gen != (uint64_t)e.gen + (e.kind == 0 ? 1u : 0u) ||
            b.seq != (e.kind == 0 ? 0u : e.kind == 2 ? 1u : before.slot.seq) ||
            (modes[m].original != modes[before.mode].original &&
             !(before.mode == 4 && e.kind == 4 && m == 5))) return 0;
    }
    bytes[bucket[b.phase]] = 4;
    return printf("%" PRIu32 " %" PRIu32 " %" PRIu32 " %" PRIu32 " %" PRIu32
                  " %" PRIu32 " %" PRIu32 " %u %u %u %u %u %u %u\n",
                  ok, m, s->boot, b.phase, b.gen, b.seq, b.used, modes[m].writer,
                  modes[m].original, bytes[0], bytes[1], bytes[2], bytes[3], bytes[4]) > 0;
}

int main(void)
{
    struct cf_lease s = {0, 1, {0}};
    uint32_t row[4];
    size_t count = 0;
    int status;
    if (!limits_ok()) {
        fputs("lease boundary test failed\n", stderr);
        return 1;
    }
    while ((status = read_row(row)) == 1) {
        ++count;
        if (!replay(&s, row)) {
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
