/* M1.6 E04. One serialized audit window, no clock or issuer implementation. */
#include "cf_use.h"
#include <stddef.h>
#include <stdint.h>

#if defined(CHECK_STEP) == defined(CHECK_PAIR)
#error Choose one use harness
#endif

_Static_assert(sizeof(struct cf_slot) == 16 && sizeof(struct cf_evidence) == 32 &&
               offsetof(struct cf_evidence, slot) == 0 && offsetof(struct cf_evidence, owner) == 4 &&
               offsetof(struct cf_evidence, gen) == 8 && offsetof(struct cf_evidence, revision) == 12 &&
               offsetof(struct cf_evidence, used) == 16 && offsetof(struct cf_evidence, until) == 20 &&
               offsetof(struct cf_evidence, grant) == 24 && offsetof(struct cf_evidence, holder) == 28,
               "evidence layout");

static _Bool same(struct cf_slot a, struct cf_slot b)
{
    return a.phase == b.phase && a.gen == b.gen && a.seq == b.seq && a.used == b.used;
}

/* Independent inventory: never use the verdict, never add the unknown sentinel. */
static uint32_t excess(struct cf_slot s, uint32_t slot, uint32_t owner, uint32_t revision,
                       uint32_t now, struct cf_evidence e)
{
    if (s.phase != 2 && s.phase != 3) return 0u;
    if (slot >= 2 || !owner || !revision || e.slot != slot || e.owner != owner ||
        e.revision != revision || e.gen != s.gen || e.used != s.used ||
        e.grant > 1 || e.holder > 2) return UINT32_MAX;
    return !e.grant || e.holder != 1 || e.until <= now ? 4u : 0u;
}

static uint32_t charge(struct cf_slot s)
{
    return 4u * ((s.phase == 0) + (s.phase == 1) + (s.phase == 2 || s.phase == 3) +
                 (s.phase == 4 || s.phase == 5) + (s.phase == 6));
}

#ifdef CHECK_STEP
static _Bool valid(struct cf_slot s)
{
    return s.phase <= 6 && s.used <= 4 && ((s.phase == 0) == (s.used == 0)) &&
           (s.phase == 0 || s.gen != 0);
}

void use_step(void)
{
    struct cf_slot s;
    struct cf_evidence e;
    uint32_t slot, owner, revision, now;
    __CPROVER_havoc_object(&s);
    __CPROVER_havoc_object(&e);
    __CPROVER_havoc_object(&slot);
    __CPROVER_havoc_object(&owner);
    __CPROVER_havoc_object(&revision);
    __CPROVER_havoc_object(&now);
    __CPROVER_assume(valid(s));
    const struct cf_slot old = s;
    const uint32_t code = cf_use(s, slot, owner, revision, now, e);
    const _Bool live = old.phase == 2 || old.phase == 3;
    const _Bool local = slot < 2 && owner != 0 && revision != 0;
    const _Bool bound = e.slot == slot && e.owner == owner && e.revision == revision &&
                        e.gen == old.gen;
    const _Bool current = live && local && bound;
    const _Bool known = e.used == old.used && e.grant <= 1 && e.holder <= 2;
    const _Bool ended = e.grant == 0 || e.holder == 0 || e.holder == 2 || now >= e.until;
    __CPROVER_assert(code == 0 || code == 1 || code == 6 || code == 7, "use.range");
    __CPROVER_assert((code == 0) == !current, "use.reject");
    __CPROVER_assert((code == 1) == (current && known && !ended), "use.keep");
    __CPROVER_assert((code == 6) == (current && known && ended), "use.end");
    __CPROVER_assert((code == 7) == (current && !known), "use.missing");
    __CPROVER_assert(code != 1 || (now != UINT32_MAX && now < e.until), "use.clock");

    /* Only 6 and 7 are ledger actions. Neither one changes gen, seq or used. */
    const _Bool issue = code == 6 || code == 7;
    const uint32_t committed = issue ? cf_step(&s, (struct cf_event){code, old.gen, old.seq, 0}) : 0;
    const uint32_t phase = code == 7 ? 6 : code == 6 ? (old.phase == 3 ? 5 : 4) : old.phase;
    __CPROVER_assert(committed == issue && s.phase == phase, "use.control");
    __CPROVER_assert((issue || same(old, s)) && old.gen == s.gen &&
                     old.seq == s.seq && old.used == s.used, "use.frame");
    __CPROVER_assert(valid(s) && charge(s) == 4 && (!live || s.phase != 0), "use.budget");
    const uint32_t before = excess(old, slot, owner, revision, now, e);
    const uint32_t after = excess(s, slot, owner, revision, now, e);
    const uint32_t offset = before == 4 ? 4u * slot : UINT32_MAX;
    __CPROVER_assert((before == 4) == (code == 6) &&
                     (before == UINT32_MAX) == (live && (!current || !known)) &&
                     (before != 4 || (offset <= 4 && offset / 4 == e.slot)), "use.audit");
    __CPROVER_assert(after == (code == 0 ? before : 0), "use.settled");

#ifdef WITNESSES
    __CPROVER_cover(code == 1 && old.phase == 2 && !old.seq && e.until == UINT32_MAX);
    __CPROVER_cover(code == 1 && old.phase == 3 && old.gen == UINT32_MAX &&
                    old.seq == UINT32_MAX && revision == UINT32_MAX && now == UINT32_MAX - 1u);
    __CPROVER_cover(code == 6 && old.phase == 2 && offset == 0 && e.grant == 1 &&
                    e.holder == 0 && now < e.until && s.phase == 4);
    __CPROVER_cover(code == 6 && old.phase == 3 && offset == 4 && e.grant == 1 &&
                    e.holder == 2 && now < e.until && s.phase == 5 && s.used == 3);
    __CPROVER_cover(code == 6 && !e.grant && e.holder == 1 && now < e.until && s.used == 1);
    __CPROVER_cover(code == 6 && e.grant == 1 && e.holder == 1 && now == e.until && !now);
    __CPROVER_cover(code == 6 && e.grant == 1 && e.holder == 1 && now == e.until &&
                    now == UINT32_MAX);
    __CPROVER_cover(code == 6 && e.grant == 1 && e.holder == 1 && now > e.until && e.until > 0);
    __CPROVER_cover(code == 7 && old.phase == 2 && e.used == old.used && !e.until &&
                    e.grant == 2 && e.holder == 3 && s.phase == 6);
    __CPROVER_cover(code == 7 && old.phase == 3 && e.used == old.used && e.grant == 1 &&
                    e.holder == 3 && now < e.until && s.phase == 6);
    __CPROVER_cover(code == 7 && e.used == old.used && e.grant == 2 && e.holder == 1 && now < e.until);
    __CPROVER_cover(code == 7 && e.used < old.used && e.grant == 1 && e.holder == 1 && now < e.until);
    __CPROVER_cover(code == 7 && e.used > old.used && !e.grant && !e.holder && now == e.until);
    __CPROVER_cover(code == 0 && live && bound && known && !ended && slot == 2 && owner && revision);
    __CPROVER_cover(code == 0 && live && bound && known && !ended && slot < 2 && !owner && revision);
    __CPROVER_cover(code == 0 && live && bound && known && !ended && slot < 2 && owner && !revision);
    __CPROVER_cover(code == 0 && live && local && known && !ended && e.slot == !slot &&
                    e.owner == owner && e.gen == old.gen && e.revision == revision);
    __CPROVER_cover(code == 0 && live && local && known && !ended && e.slot == slot &&
                    e.owner != owner && e.gen == old.gen && e.revision == revision);
    __CPROVER_cover(code == 0 && live && local && known && !ended && e.slot == slot &&
                    e.owner == owner && e.gen > 0 && e.gen < old.gen && e.revision == revision);
    __CPROVER_cover(code == 0 && live && local && known && !ended && e.slot == slot &&
                    e.owner == owner && e.gen == old.gen && e.revision > 0 && e.revision < revision);
    __CPROVER_cover(code == 0 && live && local && !known && e.slot == slot &&
                    e.owner == owner && e.gen == old.gen && e.revision > revision);
    __CPROVER_cover(code == 0 && local && bound && known && !ended && old.phase == 0);
    __CPROVER_cover(code == 0 && local && bound && known && !ended && old.phase == 1);
    __CPROVER_cover(code == 0 && local && bound && known && !ended && old.phase == 4);
    __CPROVER_cover(code == 0 && local && bound && known && !ended && old.phase == 5);
    __CPROVER_cover(code == 0 && local && bound && known && !ended && old.phase == 6);
#endif
}
#else
/* Two full cells with identical tags. Only one loses its last use. */
void use_pair(void)
{
    uint32_t pick, gen, seq, revision, now;
    _Bool busy, cache;
    __CPROVER_havoc_object(&pick);
    __CPROVER_havoc_object(&gen);
    __CPROVER_havoc_object(&seq);
    __CPROVER_havoc_object(&revision);
    __CPROVER_havoc_object(&now);
    __CPROVER_havoc_object(&busy);
    __CPROVER_havoc_object(&cache);
    __CPROVER_assume(gen && seq && revision > 1 && now < UINT32_MAX);
    const uint32_t i = pick & 1u, j = !i;
    struct cf_slot pair[2] = {{2, gen, seq, 4}, {2, gen, seq, 4}};
    pair[i].phase = busy ? 3 : 2;
    const struct cf_slot old = pair[i], neighbor = pair[j];
    const struct cf_evidence ended = {i, 31, gen, revision, 4, UINT32_MAX, 1, cache ? 2 : 0};
    const struct cf_evidence cold = {j, 32, gen, revision, 4, UINT32_MAX, 1, 1};
    const struct cf_evidence stale = {i, 31, gen, revision - 1u, 4, UINT32_MAX, 1, 1};
    const uint32_t prior = cf_use(old, i, 31, revision, now, stale);
    const uint32_t wrong = cf_use(old, i, 31, revision, now, cold);
    const uint32_t close = cf_use(old, i, 31, revision, now, ended);
    const uint32_t keep = cf_use(neighbor, j, 32, revision, now, cold);
    const uint32_t waste = excess(old, i, 31, revision, now, ended);
    const uint32_t retained = excess(neighbor, j, 32, revision, now, cold);
    __CPROVER_assert(!prior && !wrong && excess(old, i, 31, revision, now, stale) == UINT32_MAX,
                     "pair.stale");
    __CPROVER_assert(charge(old) + charge(neighbor) == 8 && waste == 4 && retained == 0 &&
                     4u * i == (i == 0 ? 0 : 4), "pair.omitted-transition");
    __CPROVER_assert(close == 6 && keep == 1, "pair.cold");
    const uint32_t moved = close == 6 || close == 7
        ? cf_step(&pair[i], (struct cf_event){close, gen, seq, 0}) : 0;
    const _Bool settled = moved == 1 && pair[i].phase == (busy ? 5 : 4) &&
        pair[i].used == 4 && pair[i].gen == gen && pair[i].seq == seq &&
        same(pair[j], neighbor) && charge(pair[0]) + charge(pair[1]) == 8 &&
        excess(pair[i], i, 31, revision, now, ended) == 0 &&
        excess(pair[j], j, 32, revision, now, cold) == 0;
    __CPROVER_assert(settled, "pair.settled");
    __CPROVER_assert(cf_use(pair[i], i, 31, revision, now, ended) == 0, "pair.no-replay");
#ifdef WITNESSES
    const _Bool complete = settled && !prior && !wrong && close == 6 && keep == 1 && waste == 4;
    __CPROVER_cover(complete && !i && !busy && !cache);
    __CPROVER_cover(complete && !i && busy && cache);
    __CPROVER_cover(complete && i && !busy && cache);
    __CPROVER_cover(complete && i && busy && !cache);
#endif
}
#endif
