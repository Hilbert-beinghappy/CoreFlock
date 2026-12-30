/* E04 only. No production caller, allocator or network is modelled here. */
#include "cf_slot.h"
#include <stdint.h>

#if defined(CHECK_STEP) == defined(CHECK_RECOVERY)
#error Select exactly one CBMC entry point
#endif

_Static_assert(sizeof(struct cf_slot) == 16, "slot must have four words and no padding");
_Static_assert(sizeof(struct cf_event) == 16, "event must have four words and no padding");

static _Bool valid(struct cf_slot s)
{
    return s.phase <= 6 && s.used <= 4 && ((s.phase == 0) == (s.used == 0))
        && (s.phase == 0 || s.gen != 0);
}

static _Bool same(struct cf_slot a, struct cf_slot b)
{
    return a.phase == b.phase && a.gen == b.gen && a.seq == b.seq && a.used == b.used;
}

#ifdef CHECK_STEP
/* Rows are phases. Columns are events in docs/m1-slot.md. X means reject.
   Use a declarative oracle and widen the successor checks before adding. */
enum { X = 7 };
static const uint32_t destination[7][10] = {
    /* reserve, acquire, rollback, partial, borrow, complete, revoke, lost, clear, reconcile */
    { 1, X, X, X, X, X, X, X, X, X },
    { X, 2, 0, 4, X, X, 6, 6, X, X },
    { X, X, X, X, 3, X, 4, 6, X, X },
    { X, X, X, X, X, 2, 5, 6, X, X },
    { X, X, X, X, X, X, X, 6, 0, X },
    { X, X, X, X, X, 4, X, 6, X, X },
    { X, X, X, X, X, X, X, X, X, 4 }
};

void slot_step(void)
{
    struct cf_slot slots[2];
    struct cf_event e;
    uint32_t selector;
    __CPROVER_havoc_object(&slots);
    __CPROVER_havoc_object(&e);
    __CPROVER_havoc_object(&selector);
    const uint32_t index = selector & 1u;
    const struct cf_slot old = slots[index];
    const struct cf_slot neighbor = slots[!index];
    __CPROVER_assume(valid(old) || old.phase > 6);
    const uint32_t accepted = cf_step(&slots[index], e);
    const struct cf_slot now = slots[index];

    const uint32_t target = old.phase < 7 && e.kind < 10 ? destination[old.phase][e.kind] : X;
    const _Bool tags = e.kind == 0
        ? e.gen == (uint64_t)old.gen + 1 && e.seq == 0 && e.size >= 1 && e.size <= 4
        : e.gen == old.gen && e.seq == (uint64_t)old.seq + (e.kind == 4) && e.size == 0;
    __CPROVER_assert(accepted == (target != X && tags), "step.exact-decision");
    __CPROVER_assert(same(slots[!index], neighbor), "step.neighbor-frame");
    __CPROVER_assert(accepted || same(now, old), "step.rejection-frame");
    __CPROVER_assert(!accepted || (valid(now) && now.phase == target), "step.phase");
    __CPROVER_assert(!accepted || (now.gen == e.gen && now.seq == e.seq), "step.identity");
    __CPROVER_assert(!accepted || now.used == (target == 0 ? 0 : e.kind == 0 ? e.size : old.used),
                     "step.byte-charge");
    __CPROVER_assert(old.phase == 0 || now.phase != 0 ||
                     (old.phase == 1 && e.kind == 2) || (old.phase == 4 && e.kind == 8),
                     "step.only-rollback-or-clear");
    __CPROVER_assert(now.gen > old.gen || (now.gen == old.gen && now.seq >= old.seq),
                     "step.no-wrap");

#ifdef WITNESSES
    /* A separate reachability run prevents vacuous success. */
    __CPROVER_cover(accepted && e.kind == 0);
    __CPROVER_cover(accepted && e.kind == 1);
    __CPROVER_cover(accepted && e.kind == 2);
    __CPROVER_cover(accepted && e.kind == 3);
    __CPROVER_cover(accepted && e.kind == 4);
    __CPROVER_cover(accepted && e.kind == 5);
    __CPROVER_cover(accepted && e.kind == 6);
    __CPROVER_cover(accepted && e.kind == 7);
    __CPROVER_cover(accepted && e.kind == 8);
    __CPROVER_cover(accepted && e.kind == 9);
    __CPROVER_cover(!accepted && old.phase > 6);
    __CPROVER_cover(!accepted && old.phase == 3 && e.kind == 5 && e.gen < old.gen);
    __CPROVER_cover(!accepted && old.phase == 0 && old.gen == UINT32_MAX &&
                    e.kind == 0 && e.gen == 0 && e.seq == 0 && e.size == 1);
    __CPROVER_cover(!accepted && old.phase == 2 && old.seq == UINT32_MAX &&
                    e.kind == 4 && e.gen == old.gen && e.seq == 0 && e.size == 0);
#endif
}

#else
/* Ledger.recover supposes that a local supervisor reports each genuine
   completion, reconciliation and clear. No progress claim without it. */
void slot_recovery(void)
{
    struct cf_slot s;
    __CPROVER_havoc_object(&s);
    __CPROVER_assume(valid(s));
    const struct cf_slot old = s;
    const uint32_t evidence[] = { 6, 5, 9, 8 };
    /* Expected phase after each report, indexed by initial phase. A report
       which leaves the phase unchanged must have been rejected. */
    const uint32_t path[7][4] = {
        { 0, 0, 0, 0 }, { 6, 6, 4, 0 }, { 4, 4, 4, 0 }, { 5, 4, 4, 0 },
        { 4, 4, 4, 0 }, { 5, 4, 4, 0 }, { 6, 6, 4, 0 }
    };
    _Bool followed = 1;
    for (uint32_t i = 0; i < 4; ++i) {
        const uint32_t before = s.phase;
        const uint32_t accepted = cf_step(&s, (struct cf_event){ evidence[i], old.gen, old.seq, 0 });
        followed = followed && s.phase == path[old.phase][i] && accepted == (before != s.phase);
        __CPROVER_assert(followed, "trace.evidence-path");
        __CPROVER_assert(valid(s) && s.gen == old.gen && s.seq == old.seq, "trace.stable-tag");
        __CPROVER_assert(i == 3 || old.phase == 0 || s.phase != 0, "trace.no-early-reuse");
    }
    __CPROVER_assert(s.phase == 0 && s.used == 0, "trace.cleaned");
#ifdef WITNESSES
    const _Bool closed = followed && s.phase == 0 && s.used == 0 && s.gen == old.gen &&
                         s.seq == old.seq;
    __CPROVER_cover(closed && old.phase == 0);
    __CPROVER_cover(closed && old.phase == 1);
    __CPROVER_cover(closed && old.phase == 2);
    __CPROVER_cover(closed && old.phase == 3 && old.seq != 0);
    __CPROVER_cover(closed && old.phase == 4);
    __CPROVER_cover(closed && old.phase == 5 && old.seq != 0);
    __CPROVER_cover(closed && old.phase == 6);
    __CPROVER_cover(closed && old.gen == UINT32_MAX && old.phase == 3 && old.seq != 0);
#endif
    if (s.gen != UINT32_MAX) {
        const uint32_t g = s.gen + 1;
        const uint32_t reserve = cf_step(&s, (struct cf_event){ 0, g, 0, 4 });
        const uint32_t acquire = cf_step(&s, (struct cf_event){ 1, g, 0, 0 });
        const uint32_t borrow = cf_step(&s, (struct cf_event){ 4, g, 1, 0 });
        __CPROVER_assert(reserve == 1 && acquire == 1 && borrow == 1 &&
                         s.phase == 3 && s.gen == g && s.seq == 1 && s.used == 4,
                         "trace.reborrow");
        const struct cf_slot live = s;
        const uint32_t late = cf_step(&s, (struct cf_event){ 5, old.gen, old.seq, 0 });
        __CPROVER_assert(late == 0 && same(live, s), "trace.late-completion");
#ifdef WITNESSES
        /* Reuse the operation number. Only the generation can distinguish
           the stale completion from the current live operation. */
        __CPROVER_cover(closed && old.phase == 3 && old.seq == 1 && reserve == 1 &&
                        acquire == 1 && borrow == 1 && live.phase == 3 && live.gen == g &&
                        live.seq == 1 && live.used == 4 && late == 0 && same(live, s));
#endif
    }
}
#endif
