/* M1.5 E04. Calls enter only through the serialized cell controller. */
#include "cf_cell.h"
#include <stddef.h>
#include <stdint.h>

#if defined(CHECK_STEP) == defined(CHECK_RECOVERY)
#error Choose one cell harness
#endif

_Static_assert(sizeof(struct cf_cell) == 24 && _Alignof(struct cf_cell) == 4 &&
               offsetof(struct cf_cell, slot) == 0 && offsetof(struct cf_cell, payload) == 16 &&
               offsetof(struct cf_cell, wiped) == 20, "cell layout");
_Static_assert(sizeof(struct cf_request) == 20 && offsetof(struct cf_request, kind) == 0 &&
               offsetof(struct cf_request, gen) == 4 && offsetof(struct cf_request, seq) == 8 &&
               offsetof(struct cf_request, index) == 12 && offsetof(struct cf_request, value) == 16,
               "request layout");

static _Bool zero(struct cf_payload p)
{
    return !p.b0 && !p.b1 && !p.b2 && !p.b3;
}

static _Bool same(struct cf_cell a, struct cf_cell b)
{
    return a.slot.phase == b.slot.phase && a.slot.gen == b.slot.gen &&
           a.slot.seq == b.slot.seq && a.slot.used == b.slot.used &&
           a.payload.b0 == b.payload.b0 && a.payload.b1 == b.payload.b1 &&
           a.payload.b2 == b.payload.b2 && a.payload.b3 == b.payload.b3 && a.wiped == b.wiped;
}

static _Bool safe(struct cf_cell c)
{
    const struct cf_slot s = c.slot;
    return s.phase <= 6 && s.used <= 4 && ((s.phase == 0) == (s.used == 0)) &&
           (s.phase == 0 || s.gen != 0) && (s.phase > 1 || zero(c.payload)) &&
           (!c.wiped || (c.wiped == 1 && s.phase == 4 && zero(c.payload)));
}

#ifdef CHECK_STEP
/* M1.1 phase by action, X means refusal. Charge a full 4 B even for size 1. */
enum { X = 7 };
static const uint32_t target[7][10] = {
    {1, X, X, X, X, X, X, X, X, X},
    {X, 2, 0, 4, X, X, 6, 6, X, X},
    {X, X, X, X, 3, X, 4, 6, X, X},
    {X, X, X, X, X, 2, 5, 6, X, X},
    {X, X, X, X, X, X, X, 6, 0, X},
    {X, X, X, X, X, 4, X, 6, X, X},
    {X, X, X, X, X, X, X, X, X, 4}
};

static uint32_t charge(uint32_t phase, uint32_t bucket)
{
    const uint32_t account[7] = {0, 1, 2, 2, 3, 3, 4};
    return phase < 7 && account[phase] == bucket ? 4u : 0u;
}

void cell_step(void)
{
    struct cf_cell pair[2];
    struct cf_request e;
    uint32_t pick, op, result[3];
    __CPROVER_havoc_object(&pair);
    __CPROVER_havoc_object(&pick);
    __CPROVER_havoc_object(&op);
    __CPROVER_havoc_object(&e);
    __CPROVER_havoc_object(&result);
    const uint32_t i = pick & 1u;
    const struct cf_cell old = pair[i], other = pair[!i];
    __CPROVER_assume(safe(old) && other.slot.phase <= 6);
    const struct cf_slot s = old.slot;
    const uint32_t bytes[4] = {old.payload.b0, old.payload.b1, old.payload.b2, old.payload.b3};
    const uint32_t left = result[0], right = result[2];
    result[1] = UINT32_MAX;
    const uint32_t ok = cf_cell_step(&pair[i], op, e, &result[1]);
    const struct cf_cell now = pair[i];

    const uint32_t k = e.kind;
    const uint32_t dest = k < 10 ? target[s.phase][k] : X;
    const _Bool identity = e.gen == s.gen && e.seq == s.seq;
    const _Bool tags = k == 0
        ? e.gen == (uint64_t)s.gen + 1 && e.seq == 0 && e.value >= 1 && e.value <= 4
        : e.gen == s.gen && e.seq == (uint64_t)s.seq + (k == 4) && e.value == 0;
    const _Bool control = op == 0 && e.index == 0 && (k != 8 || old.wiped == 1) &&
        dest != X && tags;
    const _Bool data = op == 1 && identity && s.phase == 3 && e.index < s.used && e.index < 4;
    const _Bool read = data && k == 0 && e.value == 0;
    const _Bool write = data && k == 1 && e.value <= 255;
    const _Bool erase = op == 1 && identity && s.phase == 4 && k == 2 &&
        e.index == 0 && e.value == 0;
    const uint32_t q = control ? dest : s.phase;
    const uint32_t used = !control ? s.used : q == 0 ? 0 : k == 0 ? e.value : s.used;

    __CPROVER_assert(ok == (control || read || write || erase), "cell.decision");
    __CPROVER_assert(same(other, pair[!i]) && left == result[0] && right == result[2],
                     "cell.neighbor");
    __CPROVER_assert(ok || (same(old, now) && result[1] == UINT32_MAX), "cell.refusal");
    __CPROVER_assert(now.slot.phase == q && now.slot.used == used &&
                     now.slot.gen == (control ? e.gen : s.gen) &&
                     now.slot.seq == (control ? e.seq : s.seq), "cell.slot");
    uint32_t total = 0;
    _Bool exact = 1;
    for (uint32_t b = 0; b < 5; ++b) {
        const uint32_t actual = charge(pair[0].slot.phase, b) + charge(pair[1].slot.phase, b);
        exact = exact && actual == charge(q, b) + charge(other.slot.phase, b);
        total += actual;
    }
    __CPROVER_assert(exact && total == 8, "cell.charge");
    __CPROVER_assert(!s.phase || now.slot.phase || (control &&
                     ((s.phase == 1 && k == 2) || (s.phase == 4 && k == 8 && old.wiped))),
                     "cell.no-reuse");
    __CPROVER_assert(op != 0 || k != 8 || old.wiped || (!ok && same(old, now)), "cell.no-clear");
    __CPROVER_assert(now.wiped == (control ? 0 : erase ? 1 : old.wiped), "cell.receipt");
    __CPROVER_assert(!control || k != 7 || (now.slot.phase == 6 && !now.wiped), "cell.reisolate");
    __CPROVER_assert(safe(now), "cell.safe");
    const struct cf_payload p = now.payload;
    __CPROVER_assert(erase ? zero(p) :
                     (p.b0 == (write && e.index == 0 ? e.value : bytes[0]) &&
                      p.b1 == (write && e.index == 1 ? e.value : bytes[1]) &&
                      p.b2 == (write && e.index == 2 ? e.value : bytes[2]) &&
                      p.b3 == (write && e.index == 3 ? e.value : bytes[3])), "cell.payload");
    __CPROVER_assert(result[1] == (read ? bytes[e.index] : UINT32_MAX), "cell.readback");

#ifdef WITNESSES
    __CPROVER_cover(ok && control && k == 0 && e.value == 1);
    __CPROVER_cover(ok && control && k == 1);
    __CPROVER_cover(ok && control && k == 2);
    __CPROVER_cover(ok && control && k == 3);
    __CPROVER_cover(ok && control && k == 4);
    __CPROVER_cover(ok && control && k == 5 && s.phase == 5);
    __CPROVER_cover(ok && control && k == 6 && s.phase == 3);
    __CPROVER_cover(ok && control && k == 7 && old.wiped && !now.wiped);
    __CPROVER_cover(ok && control && k == 8 && old.wiped && !now.wiped);
    __CPROVER_cover(ok && control && k == 9);
    __CPROVER_cover(ok && read && result[1] == 0);
    __CPROVER_cover(ok && read && e.index == 3 && result[1] == 255);
    __CPROVER_cover(ok && write && i == 0 && !same(old, now));
    __CPROVER_cover(ok && write && i == 1 && !same(old, now));
    __CPROVER_cover(ok && write && same(old, now));
    __CPROVER_cover(ok && erase && s.used == 1 && old.payload.b3 != 0 && zero(p));
    __CPROVER_cover(ok && erase && old.wiped && same(old, now));
    __CPROVER_cover(!ok && op == 0 && tags && k == 8 && e.index == 0 &&
                    s.phase == 4 && !old.wiped && zero(old.payload));
    __CPROVER_cover(!ok && op == 0 && tags && k == 8 && e.index == 1 && old.wiped);
    __CPROVER_cover(!ok && op == 0 && k == 0 && s.phase == 0 && s.gen == UINT32_MAX &&
                    !e.gen && !e.seq && !e.index && e.value == 1);
    __CPROVER_cover(!ok && op == 0 && k == 4 && s.phase == 2 && s.seq == UINT32_MAX &&
                    e.gen == s.gen && !e.seq && !e.index && !e.value);
    __CPROVER_cover(!ok && op == 1 && identity && s.phase == 3 && s.used == 3 &&
                    k == 1 && e.index == 3 && e.value == 1);
    __CPROVER_cover(!ok && data && k == 1 && e.value == 256);
    __CPROVER_cover(!ok && op == 1 && identity && s.phase == 5 && k == 2 && !e.index && !e.value);
    __CPROVER_cover(!ok && op == 1 && identity && s.phase == 6 && k == 2 && !e.index && !e.value);
    __CPROVER_cover(!ok && op == 1 && s.phase == 3 && k == 0 && !e.index && !e.value &&
                    e.gen > 0 && e.gen < s.gen && e.seq == s.seq);
    __CPROVER_cover(!ok && op == 1 && s.phase == 4 && k == 2 && !e.index && !e.value &&
                    e.gen == s.gen && e.seq < s.seq);
    __CPROVER_cover(!ok && op == UINT32_MAX && identity && s.phase == 3 &&
                    k == 0 && !e.index && !e.value);
#endif
}

#else
/* Every request below except the final fresh read must leave readback alone. */
static _Bool issue(struct cf_cell *c, uint32_t op, uint32_t k, uint32_t gen, uint32_t seq,
                   uint32_t index, uint32_t value, uint32_t want)
{
    const struct cf_cell before = *c;
    uint32_t result = UINT32_MAX;
    const struct cf_request e = {k, gen, seq, index, value};
    const uint32_t ok = cf_cell_step(c, op, e, &result);
    return ok == want && result == UINT32_MAX && (ok || same(*c, before)) && safe(*c);
}

void cell_recovery(void)
{
    struct cf_cell c = {0};
    uint32_t size, value;
    __CPROVER_havoc_object(&size);
    __CPROVER_havoc_object(&value);
    __CPROVER_assume(size > 0 && size <= 4 && value > 0 && value <= 255);
    const uint32_t index = size - 1;
    const _Bool live = issue(&c, 0, 0, 1, 0, 0, size, 1) &&
        issue(&c, 0, 1, 1, 0, 0, 0, 1) && issue(&c, 0, 4, 1, 1, 0, 0, 1) &&
        issue(&c, 1, 1, 1, 1, index, value, 1) && c.slot.phase == 3 && !zero(c.payload);
    __CPROVER_assert(live, "path.dirty");
    const _Bool revoked = issue(&c, 0, 6, 1, 1, 0, 0, 1) && c.slot.phase == 5 &&
        issue(&c, 1, 2, 1, 1, 0, 0, 0) && issue(&c, 0, 5, 1, 1, 0, 0, 1) &&
        c.slot.phase == 4 && !zero(c.payload) && issue(&c, 0, 8, 1, 1, 0, 0, 0);
    __CPROVER_assert(revoked, "path.wait-drain");
    const _Bool first = issue(&c, 1, 2, 1, 1, 0, 0, 1) && c.wiped && zero(c.payload);
    __CPROVER_assert(first, "path.first-wipe");
    const _Bool lost = issue(&c, 0, 7, 1, 1, 0, 0, 1) && !c.wiped && c.slot.phase == 6 &&
        issue(&c, 1, 2, 1, 1, 0, 0, 0) && issue(&c, 0, 9, 1, 1, 0, 0, 1) &&
        c.slot.phase == 4 && !c.wiped && issue(&c, 0, 8, 1, 1, 0, 0, 0);
    __CPROVER_assert(lost, "path.receipt-expired");
    const _Bool clean = issue(&c, 1, 2, 1, 1, 0, 0, 1) && c.wiped &&
        issue(&c, 0, 8, 1, 1, 0, 0, 1) && !c.wiped && !c.slot.phase && !c.slot.used &&
        c.slot.gen == 1 && c.slot.seq == 1 && zero(c.payload);
    __CPROVER_assert(clean, "path.clean");
    const _Bool fresh = issue(&c, 0, 0, 2, 0, 0, size, 1) && issue(&c, 0, 1, 2, 0, 0, 0, 1) &&
        issue(&c, 0, 4, 2, 1, 0, 0, 1) && c.slot.phase == 3 && c.slot.gen == 2 &&
        c.slot.seq == 1 && c.slot.used == size && zero(c.payload);
    __CPROVER_assert(fresh, "path.reborrow");
    const _Bool stale = issue(&c, 1, 0, 1, 1, index, 0, 0) &&
        issue(&c, 1, 1, 1, 1, index, value, 0) && issue(&c, 0, 5, 1, 1, 0, 0, 0);
    __CPROVER_assert(stale, "path.old-generation");
    const struct cf_cell before = c;
    uint32_t result = UINT32_MAX;
    const uint32_t ok = cf_cell_step(&c, 1, (struct cf_request){0, 2, 1, index, 0}, &result);
    const _Bool read = ok == 1 && result == 0 && same(c, before);
    __CPROVER_assert(read, "path.zero-read");
#ifdef WITNESSES
    const _Bool complete = live && revoked && first && lost && clean && fresh && stale && read;
    __CPROVER_cover(complete && size == 1 && value == 1);
    __CPROVER_cover(complete && size == 2);
    __CPROVER_cover(complete && size == 3);
    __CPROVER_cover(complete && size == 4 && value == 255);
#endif
}
#endif
