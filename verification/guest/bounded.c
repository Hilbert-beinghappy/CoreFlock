// SPDX-License-Identifier: AGPL-3.0-only
#include "episode.h"
#include "cf_progress.h"

static uint32_t mask, visited;

uint32_t perform(uint32_t a)
{
    __CPROVER_assert(a >= 1 && a <= 7 && !(visited & (1u << a)), "guest.once");
    visited |= 1u << a;
    return mask & (1u << a);
}

void check_guest(void)
{
    uint32_t stop;
    __CPROVER_havoc_object(&stop);
    __CPROVER_havoc_object(&mask);
    const struct record r = episode(stop);
    const uint32_t done = visited;
    const uint32_t failures = mask & done;
    __CPROVER_assert(r.errors == failures, "guest.errors");
    __CPROVER_assert((!r.first && !failures) ||
        (r.first >= 1 && r.first <= 7 && (failures & (1u << r.first)) &&
         !(failures & ((1u << r.first) - 1u))), "guest.first");
    __CPROVER_assert(r.cancel == (stop <= 7 && (done & (1u << stop)) != 0), "guest.cancel");
    __CPROVER_assert(((done & 128u) != 0) == ((mask & 2u) == 0), "guest.unmap");
    __CPROVER_assert(((done & 64u) != 0) == ((done & 16u) && !(mask & 16u)), "guest.unlock");
    __CPROVER_assert(((done & 32u) != 0) ==
        (!(mask & 30u) && !(stop >= 1 && stop <= 4)), "guest.sample");
    __CPROVER_assert(r.order == ((done & 32u) ? 1234567u : (done & 64u) ? 123467u :
        (done & 16u) ? 12347u : (done & 8u) ? 1237u : (done & 4u) ? 127u :
        (done & 128u) ? 17u : 1u), "guest.order");
    uint64_t stable,scratch,need;
    __CPROVER_havoc_object(&stable);
    __CPROVER_havoc_object(&scratch);
    __CPROVER_havoc_object(&need);
    const int ok = single_fits(stable,scratch,need);
    __CPROVER_assert(!ok || (need && need+scratch <= 822083584), "guest.budget");
    __CPROVER_assert(!single_fits(stable,scratch,1610612736), "guest.refuse");
    __CPROVER_assert(!single_fits(stable,scratch,805306369), "guest.excess");
    __CPROVER_assert(single_fits(805306368,16777216,16777216), "guest.small");
    __CPROVER_assert(invert(invert(marker(stop))) == marker(stop) &&
                     invert(marker(stop)) != marker(stop), "guest.invert");
    __CPROVER_assert(stop >= 16777216 || stop+1 <= 16777216, "guest.index");
    uint32_t d,g;
    __CPROVER_havoc_object(&d);
    __CPROVER_havoc_object(&g);
    const uint32_t cursor = fill_cursor(d,g);
    __CPROVER_assert((cursor != 0) == (g && (uint64_t)d+g <= BLOCK_BYTES), "guest.fill");
    __CPROVER_assert(!cursor || (cursor > d && cursor == d+g), "guest.exact");
    __CPROVER_assert(d >= LOCAL_BLOCKS || (d*BLOCK_BYTES+BLOCK_BYTES <= 16777216 &&
        d*64+63 < 512), "guest.extent");
    const uint32_t phase = read_step(LOCAL_BLOCKS,d,g);
    __CPROVER_assert((phase == 17) == (d == 16 && g == 1), "guest.finish");
    __CPROVER_assert(g == 1 || !read_step(LOCAL_BLOCKS,phase,1), "guest.sticky");
    __CPROVER_assert(invert((uint8_t)(d%256u)) == ((d%256u)^255u), "guest.complement");
    const uint32_t full = read_step(STABLE_BLOCKS,d,g);
    __CPROVER_assert((full == 769) == (d == 768 && g == 1), "guest.full_finish");
    __CPROVER_assert(g == 1 || !read_step(STABLE_BLOCKS,full,1), "guest.full_stop");
    __CPROVER_assert(d >= STABLE_BLOCKS || (d*BLOCK_BYTES+BLOCK_BYTES <= 805306368 &&
        d*64+63 < 24576), "guest.full_extent");
    __CPROVER_assert(!read_step(d,1,1) || d == 8 || d == 384, "guest.count");
    uint64_t checked;
    __CPROVER_havoc_object(&checked);
    const unsigned accepted = fresh_tenant(stable,scratch,need,checked);
    __CPROVER_assert(!fresh_tenant(stable,scratch,stable,checked), "guest.replay");
    __CPROVER_assert(!accepted || checked == 822083584, "guest.clean");
    __CPROVER_assert(!accepted || (stable && scratch > stable && scratch == need), "guest.epoch");
    __CPROVER_assert(!stable || scratch <= stable ||
        fresh_tenant(stable,scratch,scratch,822083584), "guest.fresh");
    const uint32_t x = second_slot(384,0,d), y = second_slot(384,1,d);
    __CPROVER_assert(d >= 384 || (x < 384 && y < 384), "guest.route_bounds");
    __CPROVER_assert(d >= 384 || (5*x+1)%384 == 383-d, "guest.route_local");
    __CPROVER_assert(d >= 384 || y == (35*d+16)%384, "guest.route_remote");
    __CPROVER_assert((g <= 1 && d < 384) || second_slot(384,g,d) == UINT32_MAX, "guest.route_invalid");
    const uint32_t lx = second_slot(1536,0,d), ly = second_slot(1536,1,d);
    __CPROVER_assert(d >= 1536 || (lx < 1536 && ly < 1536), "guest.large_bounds");
    __CPROVER_assert(d >= 1536 || (5*lx+1)%1536 == 1535-d, "guest.large_local");
    __CPROVER_assert(d >= 1536 || ly == (35*d+16)%1536, "guest.large_remote");
    __CPROVER_assert((g <= 1 && d < 1536) || second_slot(1536,g,d) == UINT32_MAX, "guest.large_invalid");
    __CPROVER_assert(g == 384 || g == 1536 || second_slot(g,0,d) == UINT32_MAX, "guest.invalid_size");
    const uint32_t stage = stream_complete(d,g,stop,mask);
    __CPROVER_assert(!stage || (d >= 384 && d < 768 && g == d && stop == 1 && mask == 1),
                     "guest.stage_guard");
    __CPROVER_assert((stage == 768) == (d == 767 && g == 767 && stop == 1 && mask == 1),
                     "guest.stage_end");
    __CPROVER_assert(!stage || (g*64 >= 24576 && g*64+63 < 49152), "guest.stage_range");
    __CPROVER_assert(stage || !stream_complete(stage,g,1,1), "guest.stage_stop");
    struct cf_progress_record event;
    __CPROVER_havoc_object(&event);
    const uint32_t next = cf_progress(384,1,d,event);
    __CPROVER_assert(!next || (d && d <= 1536 && next == d+1 && event.seq == d &&
        event.verified == 1 && event.id < 768), "guest.read_cursor");
    __CPROVER_assert(!next || !cf_progress(384,1,next,event), "guest.read_replay");
    struct cf_progress_record wrong = event;
    wrong.evict ^= 1u;
    __CPROVER_assert(!next || !cf_progress(384,1,d,wrong), "guest.read_changed");
    struct reclaim_time t;
    __CPROVER_havoc_object(&t);
    const unsigned delivery = full_reclaim(t,checked);
    __CPROVER_assert(!delivery || (t.stop <= t.last && t.last <= t.erased &&
        t.erased <= t.unlocked && t.unlocked <= t.removed && t.removed <= t.written &&
        t.written <= t.checked && checked == 3221225472ULL), "guest.delivery");
    __CPROVER_assert(!delivery || ((delivery == 1) == (t.written-t.stop <= 5000000000ULL)),
        "guest.deadline");
    const unsigned reuse = reclaim_ok(t,checked);
    __CPROVER_assert(!reuse || (t.stop <= t.removed && t.erased <= t.removed &&
        t.removed <= t.written && t.written <= t.checked), "guest.release");
    __CPROVER_assert(!reuse || checked == 16777216, "guest.bytes");
    __CPROVER_assert(!reuse || ((t.last-t.stop)+(t.erased-t.last)+(t.unlocked-t.erased)+
        (t.removed-t.unlocked)+(t.written-t.removed) == t.written-t.stop &&
        t.written-t.stop <= t.checked-t.stop), "guest.elapsed");
    const unsigned loan = reloan_ok(stop,stable,scratch,need,g,t.removed,checked);
    __CPROVER_assert(!loan || (!g && !t.removed && checked == 8*2097152 &&
        scratch > stable && scratch == need && stable && stop < 3), "guest.drained");
    __CPROVER_assert(!reloan_ok(stop,stable,scratch,stable,0,0,16777216), "guest.stale");
    __CPROVER_assert(stop >= 3 || !stable || scratch <= stable ||
        reloan_ok(stop,stable,scratch,scratch,0,0,16777216), "guest.live");
    struct pool_limits l;
    __CPROVER_havoc_object(&l);
    const int fits = pool_fits(stop,l);
    __CPROVER_assert(!fits || ((stop == 1 || stop == 4) && l.memory == stop*1073741824ULL &&
        l.combined == l.memory && !l.swap && l.ancestor >= l.memory && l.grouped == 1),
        "guest.pool_cap");
    __CPROVER_assert(!fits || (l.prior+l.extra+stop*822083584ULL <= l.soft &&
        l.soft <= l.hard && l.extra <= l.io), "guest.pool_lock");
    __CPROVER_assert(!fits || (l.io <= stop*33554432ULL && l.control <= stop*33554432ULL &&
        l.process <= stop*50331648ULL && stop*822083584ULL+l.io+l.control+l.process+
        stop*134217728ULL <= l.memory), "guest.pool_reserve");
    struct cf_mapping sample;
    __CPROVER_havoc_object(&sample);
    const int capacity_ok = capacity_mapping(stop,sample);
    __CPROVER_assert(!capacity_ok || ((stop == 1 || stop == 4) && sample.count == 1 &&
        sample.locked == stop*822083584ULL && sample.rss == sample.locked &&
        sample.hi-sample.lo == sample.locked && !sample.swap), "guest.exact_mapping");
    __CPROVER_assert(!capacity_ok || (sample.pid == sample.owner && sample.observed == sample.epoch &&
        sample.epoch && sample.flags == 63 && !sample.ksm && !sample.file && !sample.shared),
        "guest.mapping_owner");
    __CPROVER_assert(!capacity_fits(4,6442450944ULL) && capacity_fits(4,16777216) &&
        !capacity_fits(1,1610612736), "guest.single_limit");
    __CPROVER_assert(!capacity_fresh(stable,scratch,need,checked) ||
        (need != stable && need == scratch && checked == 802816ULL*4096), "guest.clean_reuse");
#ifdef WITNESSES
    __CPROVER_cover(capacity_ok && stop == 1);
    __CPROVER_cover(capacity_ok && stop == 4);
    __CPROVER_cover(capacity_fresh(stable,scratch,need,checked));
    __CPROVER_cover(fits && stop == 1 && l.soft == 822083584);
    __CPROVER_cover(fits && stop == 4 && l.soft == 3288334336ULL);
    __CPROVER_cover(fits && stop == 4 && l.prior == 4096 && l.extra == 4096);
    __CPROVER_cover(loan && !stop);
    __CPROVER_cover(loan && stop == 1);
    __CPROVER_cover(loan && stop == 2);
    __CPROVER_cover(reuse && t.written > t.removed);
    __CPROVER_cover(delivery == 1 && t.written-t.stop == 5000000000ULL && t.checked > t.written);
    __CPROVER_cover(delivery == 2 && t.written-t.stop == 5000000001ULL);
    __CPROVER_cover(!reuse && checked == 16777215 && reclaim_ok(t,16777216));
    __CPROVER_cover(!reuse && checked == 16777216 && t.written < t.removed);
    __CPROVER_cover(d == 1535 && lx < 1536 && ly < 1536);
    __CPROVER_cover(d == 1536 && lx == UINT32_MAX && ly == UINT32_MAX);
    __CPROVER_cover(next == 1537);
    __CPROVER_cover(next == 386);
    __CPROVER_cover(stage == 768);
    __CPROVER_cover(d == 384 && g == 384 && stop == 1 && !mask && !stage);
    __CPROVER_cover(d == 383 && x < 384 && y < 384);
    __CPROVER_cover(d == 384 && x == UINT32_MAX);
    __CPROVER_cover(accepted);
    __CPROVER_cover(stable == 11 && scratch == 12 && need == 11 && checked == 822083584 && !accepted);
    __CPROVER_cover(full == 769);
    __CPROVER_cover(d == 768 && !g && !full);
    __CPROVER_cover(cursor == BLOCK_BYTES && g == 1);
    __CPROVER_cover(phase == 17);
    __CPROVER_cover(d == 16 && !g && !phase);
    __CPROVER_cover(ok && need == 805306368);
    __CPROVER_cover(ok && need == 16777216);
    __CPROVER_cover(!r.errors && !r.cancel && r.order == 1234567);
    __CPROVER_cover(r.first == 1);
    __CPROVER_cover(r.first == 4 && r.order == 12347);
    __CPROVER_cover(r.cancel && r.order == 123467);
    __CPROVER_cover(r.first == 5 && r.errors == 224);
    __CPROVER_cover(r.first == 7);
#endif
}
