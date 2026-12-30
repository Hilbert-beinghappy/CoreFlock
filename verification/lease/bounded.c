/* M1.3 E04. One ordered local writer. No network, clock or evidence source. */
#include "cf_lease.h"
#include <stdint.h>

#if defined(CHECK_STEP) == defined(CHECK_RECOVERY)
#error Choose one lease harness
#endif

_Static_assert(sizeof(struct cf_lease) == 24, "lease ABI");
_Static_assert(sizeof(struct cf_notice) == 16, "notice ABI");

static _Bool equal(struct cf_lease a, struct cf_lease b)
{
    return a.mode == b.mode && a.boot == b.boot && a.slot.phase == b.slot.phase &&
           a.slot.gen == b.slot.gen && a.slot.seq == b.slot.seq && a.slot.used == b.slot.used;
}

#ifdef CHECK_STEP
/* Read the protocol by action, without using the packed rows or slot engine. */
static uint32_t destination(uint32_t m, uint32_t action, _Bool last)
{
    switch (action) {
    case 0: case 1: case 2: case 3: case 4:
        return m == action ? m + 1 : m;
    case 5:
        if (m == 1) return 7;
        if (m == 2 || m == 4) return 8;
        if (m == 3) return 6;
        if (m == 5) return 9;
        break;
    case 6: case 9:
        if (m == 0) return 12;
        if (m == 5 || m == 10) return 9;
        if (m <= 8) return 7;
        break;
    case 7:
        if (m == 6 || m == 7) return 8;
        if (m == 9) return 10;
        break;
    case 8:
        if (m == 8) return last ? 12 : 0;
        if (m == 10) return 11;
        break;
    case 10: return m == 12 ? 0 : m;
    case 11: return m == 1 ? 0 : m;
    case 12: return m == 1 ? 8 : m;
    default: break;
    }
    return m;
}

static const uint32_t phase[13] = {0, 1, 2, 3, 2, 2, 5, 6, 4, 6, 4, 0, 0};

static _Bool legal(struct cf_lease s)
{
    return s.mode <= 12 && s.boot > 0 && s.slot.phase == phase[s.mode] &&
           s.slot.used <= 4 && (s.slot.phase == 0 ? s.slot.used == 0 :
                               s.slot.used > 0 && s.slot.gen > 0);
}

/* Stronger necessary conditions on a replay, not a substitute for replay. */
static _Bool replay_shape(struct cf_lease s)
{
    const uint32_t m = s.mode;
    return s.slot.used == (s.slot.phase == 0 ? 0 : 4) && s.slot.seq <= 1 &&
           ((m != 1 && m != 2) || s.slot.seq == 0) &&
           ((m < 3 || m == 7 || m == 8 || m == 12) || s.slot.seq == 1) &&
           (s.boot < UINT32_MAX || m >= 7);
}

static _Bool moved(uint32_t m)
{
    return m == 5 || m == 9 || m == 10 || m == 11;
}

void lease_step(void)
{
    struct cf_lease pair[2];
    struct cf_notice e;
    uint32_t pick;
    __CPROVER_havoc_object(&pair);
    __CPROVER_havoc_object(&e);
    __CPROVER_havoc_object(&pick);
    const uint32_t i = pick & 1u;
    const struct cf_lease old = pair[i], other = pair[!i];
    __CPROVER_assume(legal(old));
    const uint32_t ok = cf_lease_step(&pair[i], e);
    const struct cf_lease now = pair[i];
    const _Bool last = old.boot == UINT32_MAX;
    const uint32_t m = destination(old.mode, e.kind, last);
    const _Bool known = e.boot == old.boot && e.gen == old.slot.gen && e.evidence == 1;
    const uint64_t boot = (uint64_t)old.boot + (e.kind == 9);
    const uint64_t gen = (uint64_t)old.slot.gen + (e.kind == 0);
    const uint64_t seq = e.kind == 0 ? 0 : (uint64_t)old.slot.seq + (e.kind == 2);
    const _Bool grant = known && (!last || (e.kind >= 5 && e.kind <= 8)) &&
        (old.mode != m || boot != old.boot) && gen <= UINT32_MAX && seq <= UINT32_MAX;
    const uint32_t used = phase[m] == 0 ? 0 : e.kind == 0 ? 4 : old.slot.used;
    __CPROVER_assert(ok == grant, "lease.decision");
    __CPROVER_assert(equal(pair[!i], other), "lease.neighbor");
    __CPROVER_assert((ok == 0) == equal(now, old), "lease.frame");
    __CPROVER_assert(legal(now) && (!ok || now.mode == m), "lease.mode-phase");
    __CPROVER_assert(!ok || (now.boot == boot && now.slot.gen == gen &&
                     now.slot.seq == seq && now.slot.used == used), "lease.finite-words");
    __CPROVER_assert(!replay_shape(old) || replay_shape(now), "lease.replay-shape");
    __CPROVER_assert(moved(now.mode) == (moved(old.mode) || (ok && e.kind == 4)),
                     "lease.original");
    __CPROVER_assert((old.slot.phase != 3 && old.slot.phase != 5 && old.slot.phase != 6) ||
                     (now.slot.phase != 0 && now.slot.phase != 1), "lease.hazard");
    __CPROVER_assert(!ok || (e.kind != 6 && e.kind != 9) || old.slot.phase == 0 ||
                     now.slot.phase == 6, "lease.isolation");
    __CPROVER_assert(!ok || e.kind != 5 || (now.mode != 0 && now.mode != 5),
                     "lease.revoke");
#ifdef WITNESSES
    __CPROVER_cover(ok && e.kind == 0);
    __CPROVER_cover(ok && e.kind == 1);
    __CPROVER_cover(ok && e.kind == 2);
    __CPROVER_cover(ok && e.kind == 3);
    __CPROVER_cover(ok && e.kind == 4);
    __CPROVER_cover(ok && e.kind == 5);
    __CPROVER_cover(ok && e.kind == 6);
    __CPROVER_cover(ok && e.kind == 7);
    __CPROVER_cover(ok && e.kind == 8);
    __CPROVER_cover(ok && e.kind == 9 && old.mode == now.mode);
    __CPROVER_cover(ok && e.kind == 10);
    __CPROVER_cover(ok && e.kind == 11);
    __CPROVER_cover(ok && e.kind == 12);
    __CPROVER_cover(!ok && known && e.kind == UINT32_MAX);
    __CPROVER_cover(!ok && e.evidence == 0 && e.kind == 4 && old.mode == 4 && !last &&
                    e.boot == old.boot && e.gen == old.slot.gen);
    __CPROVER_cover(!ok && e.evidence > 1 && e.kind == 7 && old.mode == 7 &&
                    e.boot == old.boot && e.gen == old.slot.gen);
    __CPROVER_cover(!ok && e.boot > 0 && e.boot < old.boot && e.gen == old.slot.gen &&
                    e.evidence == 1 && e.kind == 7 && old.mode == 7);
    __CPROVER_cover(!ok && e.gen > 0 && e.gen < old.slot.gen && e.boot == old.boot &&
                    e.evidence == 1 && e.kind == 3 && old.mode == 3 && !last);
    __CPROVER_cover(!ok && known && !last && old.mode == 0 && e.kind == 0 &&
                    old.slot.gen == UINT32_MAX);
    __CPROVER_cover(!ok && known && !last && old.mode == 2 && e.kind == 2 &&
                    old.slot.seq == UINT32_MAX);
    __CPROVER_cover(!ok && known && last && old.mode == 12 && e.kind == 10);
    __CPROVER_cover(!ok && known && last && e.kind == 9);
#endif
}
#else
static uint32_t issue(struct cf_lease *s, uint32_t action, uint32_t evidence)
{
    return cf_lease_step(s, (struct cf_notice){action, s->boot, s->slot.gen, evidence});
}

void lease_recovery(void)
{
    uint32_t boot, gen;
    _Bool publish;
    __CPROVER_havoc_object(&boot);
    __CPROVER_havoc_object(&gen);
    __CPROVER_havoc_object(&publish);
    __CPROVER_assume(boot > 0 && boot < UINT32_MAX && gen > 0);
    struct cf_lease s = {3, boot, {3, gen, 1, 4}};
    const struct cf_lease sending = s;
    const uint32_t early = issue(&s, 4, 1);
    __CPROVER_assert(!early && equal(s, sending), "path.unverified");
    if (publish) {
        const uint32_t checked = issue(&s, 3, 1);
        const uint32_t commit = issue(&s, 4, 1);
        const struct cf_lease done = s;
        const uint32_t duplicate = issue(&s, 4, 1);
        __CPROVER_assert(checked && commit && s.mode == 5 && !duplicate && equal(s, done),
                         "path.publish-once");
    } else {
        const uint32_t revoke = issue(&s, 5, 1);
        __CPROVER_assert(revoke && s.mode == 6 && s.slot.phase == 5, "path.wait-drain");
    }
    const uint32_t restart = issue(&s, 9, 1);
    const struct cf_lease frozen = s;
    __CPROVER_assert(restart && s.boot == boot + 1 && s.mode == (publish ? 9 : 7) &&
                     s.slot.phase == 6 && s.slot.used == 4, "path.restart");
    const uint32_t stale = cf_lease_step(&s, (struct cf_notice){7, boot, gen, 1});
    __CPROVER_assert(!stale && equal(s, frozen), "path.old-boot");
    const uint32_t first = issue(&s, 7, 1);
    const uint32_t lost = issue(&s, 6, 1);
    const uint32_t invalid = issue(&s, 7, 0);
    const uint32_t premature = issue(&s, 8, 1);
    __CPROVER_assert(first && lost && !invalid && !premature && equal(s, frozen),
                     "path.repeated-loss");
    const uint32_t drained = issue(&s, 7, 1);
    const uint32_t clear = issue(&s, 8, 1);
    const _Bool last = boot == UINT32_MAX - 1u;
    const _Bool settled = drained && clear && s.mode == (publish ? 11 : last ? 12 : 0) &&
        s.boot == boot + 1 && s.slot.gen == gen && s.slot.seq == 1 &&
        s.slot.phase == 0 && s.slot.used == 0;
    __CPROVER_assert(settled, "path.clear");
    if (last) {
        const struct cf_lease final = s;
        const uint32_t reopen = issue(&s, 10, 1);
        const uint32_t retry = issue(&s, 0, 1);
        __CPROVER_assert(!reopen && !retry && equal(s, final), "path.exhausted");
    }
#ifdef WITNESSES
    __CPROVER_cover(settled && publish && last);
    __CPROVER_cover(settled && publish && !last);
    __CPROVER_cover(settled && !publish && last);
    __CPROVER_cover(settled && !publish && !last);
#endif
}
#endif
