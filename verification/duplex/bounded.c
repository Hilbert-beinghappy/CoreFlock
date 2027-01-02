// SPDX-License-Identifier: AGPL-3.0-only
#include "ping.h"
#include "live.h"
#include "object.h"
#include "cf_grain.h"
#include "cf_backing.h"
#include "cf_page_pair.h"
#include "page_fixture.h"
void check_duplex(void)
{
    struct cf_backing host;
    __CPROVER_havoc_object(&host);
    const uint32_t backed = cf_backed_bytes(host);
    __CPROVER_assert(!backed || backed == 3288334336u, "duplex.backing_bound");
    __CPROVER_assert((backed != 0) == (host.events == 1 && host.matched == 1 &&
        host.pinned == 1 && host.removed == 1 && host.pages == 802816 &&
        host.touched == 802816 && host.tracked == 802816 &&
        !host.unauthorized && !host.gaps), "duplex.backing_complete");
    uint32_t logical,width_pages;
    __CPROVER_havoc_object(&logical);
    __CPROVER_havoc_object(&width_pages);
    const unsigned first = first_page(logical,width_pages);
    __CPROVER_assert(logical >= 1024 || (mate_page(logical) < 1024 &&
        mate_page(mate_page(logical)) == logical && mate_page(logical)%512 == logical%512 &&
        mate_page(logical) != logical), "duplex.fixture_mate");
    __CPROVER_assert(first == 1024 || (first <= logical && logical < first+width_pages &&
        first+width_pages <= 1024 && first/512 == (first+width_pages-1)/512),
        "duplex.fixture_range");
    __CPROVER_assert((compact_page(logical) < 1024) == (logical < 512 ||
        (logical >= 786432 && logical < 786944)), "duplex.fixture_physical");
    const struct page_request trace_req = page_trace(logical,width_pages);
    __CPROVER_assert((trace_req.bytes != 0) == (logical < 8 && width_pages < 1280) &&
        trace_req.address+trace_req.bytes <= 4194304, "duplex.trace_extent");
    __CPROVER_assert(logical != 4 || !trace_req.bytes || (trace_req.address%4096 == 4095 &&
        trace_req.bytes == 2 && trace_req.write), "duplex.trace_cross");
    __CPROVER_assert(logical != 5 || !trace_req.bytes || trace_req.write == (width_pages%10 < 3),
        "duplex.trace_mix");
    const unsigned trace_span = page_span(trace_req.address,trace_req.bytes);
    __CPROVER_assert(trace_span <= trace_req.bytes && (!trace_req.bytes || trace_span) &&
        trace_req.address%4096+trace_span <= 4096, "duplex.trace_piece");
    __CPROVER_assert(trace_span == trace_req.bytes || ((trace_req.address+trace_span)%4096 == 0 &&
        page_span(trace_req.address+trace_span,trace_req.bytes-trace_span) == trace_req.bytes-trace_span),
        "duplex.trace_tail");
    const unsigned trace_ticket = page_ticket(logical,width_pages,1);
    __CPROVER_assert((trace_ticket != 0) == (trace_req.bytes != 0) && trace_ticket <= 20480 &&
        (!trace_ticket || (trace_ticket-1 == page_ticket(logical,width_pages,0) &&
        (trace_ticket-1)/2560 == logical && (trace_ticket-1)%2560/2 == width_pages)),
        "duplex.trace_ticket");
    struct cf_page_pair pp;
    uint32_t move_id,page_verified,stop_move;
    __CPROVER_havoc_object(&pp);
    __CPROVER_havoc_object(&move_id);
    __CPROVER_havoc_object(&page_verified);
    __CPROVER_havoc_object(&stop_move);
    const struct cf_page_pair out_pair = cf_page_exchange(pp,move_id,page_verified,stop_move);
    const _Bool moved = out_pair.a.position != pp.a.position;
    __CPROVER_assert(!moved || (out_pair.b.position == pp.a.position &&
        out_pair.a.position == pp.b.position && out_pair.a.position < 1572864 &&
        out_pair.b.position < 1572864 && (out_pair.a.position < 786432) !=
        (out_pair.b.position < 786432)), "duplex.page_swap");
    __CPROVER_assert(!moved || (!stop_move && page_verified == 1 && !pp.a.loans && !pp.b.loans &&
        pp.a.policy && pp.a.policy == pp.b.policy && pp.a.pending == move_id &&
        pp.b.pending == move_id && pp.a.last < move_id && pp.b.last < move_id),
        "duplex.page_drained");
    __CPROVER_assert(!moved || (out_pair.a.epoch == out_pair.b.epoch &&
        out_pair.a.epoch > pp.a.epoch && out_pair.a.epoch > pp.b.epoch &&
        !out_pair.a.pending && !out_pair.b.pending && out_pair.a.last == move_id &&
        out_pair.b.last == move_id), "duplex.page_epoch");
    __CPROVER_assert(out_pair.a.version == pp.a.version && out_pair.b.version == pp.b.version &&
        out_pair.a.flags == pp.a.flags && out_pair.b.flags == pp.b.flags, "duplex.page_value");
    __CPROVER_assert(moved || (out_pair.b.position == pp.b.position &&
        out_pair.a.epoch == pp.a.epoch && out_pair.b.epoch == pp.b.epoch &&
        out_pair.a.last == pp.a.last && out_pair.b.last == pp.b.last &&
        out_pair.a.pending == pp.a.pending && out_pair.b.pending == pp.b.pending),
        "duplex.page_unchanged");
    __CPROVER_assert(!moved || cf_page_exchange(out_pair,move_id,1,0).a.position ==
        out_pair.a.position, "duplex.page_once");
    struct cf_grain_window gw;
    uint32_t level,hot;
    __CPROVER_havoc_object(&gw);
    __CPROVER_havoc_object(&level);
    __CPROVER_havoc_object(&hot);
    const struct cf_grain_choice ch = cf_grain_step(level,hot,gw);
    const _Bool valid_grain = level && level <= 4 && hot <= 1 && gw.completed == 256 &&
        gw.fetched && gw.fetched <= 536870912 && gw.useful <= gw.fetched &&
        gw.saved <= gw.trips && gw.pressure <= 1 && gw.busy <= 1 && gw.cancelled <= 1;
    __CPROVER_assert((ch.level != 0) == valid_grain && ch.level <= 4, "duplex.grain_valid");
    __CPROVER_assert(!ch.level || (level <= ch.level+1 && ch.level <= level+1), "duplex.grain_step");
    __CPROVER_assert(!ch.level || (!gw.cancelled && !gw.busy) ||
        (ch.blocked && ch.level == level && !ch.hot), "duplex.grain_frozen");
    __CPROVER_assert(!ch.prefetch || (valid_grain && !gw.pressure && !gw.busy && !gw.cancelled),
                     "duplex.grain_pressure");
    __CPROVER_assert(!ch.level || gw.busy || gw.cancelled || ((ch.level < level) ==
        (level > 1 && (4ULL*gw.useful < gw.fetched || gw.extra > gw.budget))), "duplex.grain_down");
    __CPROVER_assert((ch.level > level) == (valid_grain && level < 4 && hot &&
        4ULL*gw.useful >= 3ULL*gw.fetched && gw.extra <= gw.budget && gw.saved &&
        !gw.pressure && !gw.busy && !gw.cancelled), "duplex.grain_up");
    __CPROVER_assert(ch.hot == (valid_grain && !gw.pressure && !gw.busy && !gw.cancelled &&
        ch.level == level && 4ULL*gw.useful >= 3ULL*gw.fetched && gw.extra <= gw.budget),
        "duplex.grain_history");
    struct ping c,d;
    uint32_t g,n,s;
    __CPROVER_havoc_object(&c);
    __CPROVER_havoc_object(&d);
    __CPROVER_havoc_object(&g);
    __CPROVER_havoc_object(&n);
    __CPROVER_havoc_object(&s);
    const _Bool ok = match_pair(g,n,s,c,d);
    const _Bool possible = g && n && n <= 200 && (s == 1 || s == 2);
    const struct ping a = packet(g,n,s,1), b = packet(g,n,s,2);
    const unsigned char *x = (const unsigned char *)&a, *y = (const unsigned char *)&b;
    const unsigned char *u = (const unsigned char *)&c, *v = (const unsigned char *)&d;
    _Bool same = 1;
    for (unsigned i=0; i<16; ++i) if (x[i] != u[i] || y[i] != v[i]) same = 0;
    __CPROVER_assert(ok == (possible && same), "duplex.exact");
    __CPROVER_assert(!ok || !match_pair(g,n+1,s,c,d), "duplex.replay");
    __CPROVER_assert(!ok || !match_pair(g,n,s,d,c), "duplex.swap");
    uint32_t hello,guard;
    __CPROVER_havoc_object(&hello);
    __CPROVER_havoc_object(&guard);
    const uint32_t idle = cf_consume(CF_BINDING,1,binding_ticket(hello == 1,ok && n == 1),guard);
    __CPROVER_assert((idle == CF_IDLE) == (hello == 1 && guard == 1 &&
        possible && same && n == 1), "duplex.idle");
    __CPROVER_assert(!idle || idle == CF_IDLE, "duplex.range");
    uint64_t start,now;
    uint32_t budget;
    __CPROVER_havoc_object(&start);
    __CPROVER_havoc_object(&now);
    __CPROVER_havoc_object(&budget);
    const uint32_t left = remaining(start,now,budget);
    __CPROVER_assert(left <= budget, "duplex.budget");
    __CPROVER_assert((left > 0) == (now >= start && now-start < budget), "duplex.deadline");
    __CPROVER_assert(!left || (now-start == budget-left), "duplex.elapsed");
    struct meter m;
    uint32_t lane,bytes;
    __CPROVER_havoc_object(&m);
    __CPROVER_havoc_object(&lane);
    __CPROVER_havoc_object(&bytes);
    const uint64_t prev = m.previous;
    const uint32_t permit = charge(&m,now,lane,bytes);
    __CPROVER_assert(permit != 1 || (now >= prev && now >= m.start &&
        now-m.start < 7200000 && bytes && ((!lane && bytes <= 1024) ||
        (lane == 1 && bytes <= 16384))), "duplex.charged");
    __CPROVER_assert(permit != 1 || charge(&m,now,lane,bytes) == 0, "duplex.retry");
    __CPROVER_assert(permit != 2 || charge(&m,m.start,1,1) == 2, "duplex.latched");
    __CPROVER_assert(reply_bytes(n) <= 32, "duplex.width");
    if (n > 0 && n <= 200)
        __CPROVER_assert((reply_bytes(n-1) == 32) == (n > 2), "duplex.adjacent");
    struct trial_key k;
    struct span_header hdr;
    uint32_t pos,observed,digest;
    __CPROVER_havoc_object(&k);
    __CPROVER_havoc_object(&hdr);
    __CPROVER_havoc_object(&pos);
    __CPROVER_havoc_object(&observed);
    __CPROVER_havoc_object(&digest);
    const uint32_t end = propose_span(k,pos,hdr);
    const uint32_t result = finish_span(k,pos,end,observed,digest);
    __CPROVER_assert(!result || (end && end > pos && end <= k.total &&
        end-pos == observed && observed == cf_decode32(hdr.word[11]) &&
        observed <= 16384 && k.total <= 2097152), "duplex.span");
    __CPROVER_assert(!result || (k.binding == cf_decode32(hdr.word[0]) &&
        k.op == cf_decode32(hdr.word[4]) && pos == cf_decode32(hdr.word[10])), "duplex.key");
    __CPROVER_assert(result != 2 || (end == k.total && digest == 1), "duplex.verified");
    const uint32_t proposed = propose_span(k,pos,make_span(k,pos));
    __CPROVER_assert(!proposed || proposed-pos == span_width(k.total,pos), "duplex.progress");
    const unsigned op = flow_op(n,s,g);
    const unsigned alt = flow_op(lane,bytes,observed);
    __CPROVER_assert(!op || (op >= 129 && op <= 320), "duplex.flow_range");
    __CPROVER_assert(!op || op != alt || (n == lane && s == bytes && g == observed),
                     "duplex.flow_unique");
    __CPROVER_assert((active_flow(n,1) && active_flow(n,2)) == (n == 3), "duplex.both");
    const uint32_t bound = object_budget(n >= 129);
    __CPROVER_assert((n >= 129 ? bound == 30000 : bound == 10000) &&
        !remaining(0,bound,bound), "duplex.stream_window");
    const unsigned phase = swap_step(n,s,g,lane,bytes,observed);
    __CPROVER_assert(!phase || (phase == n+1 && phase <= 7 && s == phase &&
        g && g <= 96 && g == lane && bytes == 1 && observed == 1), "duplex.phase");
    const unsigned move = swap_op(n,s);
    if (move) {
        const struct trial_key trial = {1,move,2097152};
        __CPROVER_assert(move >= 321 && move <= 512 && object_id(trial) == swap_source(n-1,s)
            && object_id(trial) == swap_source(n,3-s), "duplex.owner");
    }
    const unsigned beat = renew(start,now,n,s,g,lane,bytes);
    __CPROVER_assert(!beat || (now >= start && now-start < 30000 && beat == n && n <= 24 &&
        s == n && g == 1 && lane == 1 && !bytes), "duplex.renew");
    __CPROVER_assert(!renew(start,now,n,s,1,1,1), "duplex.withdraw");
    const unsigned req = supervisor_ticket(n,s), seen = supervisor_ticket(g,lane);
    const struct cf_completion message = {cf_encode32(seen),cf_encode32(lane),cf_encode32(1)};
    const unsigned next = cf_consume(s,req,message,bytes);
    __CPROVER_assert(!req || (req >= 2 && req <= 385), "duplex.tickets");
    __CPROVER_assert(!next || (bytes == 1 && n == g && s == lane &&
        next == (s == 5 ? 2 : s+1)), "duplex.supervisor");
    uint64_t prior;
    __CPROVER_havoc_object(&prior);
    const uint64_t sum = wait_add(prior,start,now);
    __CPROVER_assert((sum != UINT64_MAX) == (now >= start && now-start < UINT64_MAX-prior),
                      "duplex.wait_valid");
    __CPROVER_assert(sum == UINT64_MAX || (sum >= prior && sum-prior == now-start),
                      "duplex.wait_exact");
    __CPROVER_assert(wait_add(UINT64_MAX,start,now) == UINT64_MAX, "duplex.wait_latched");
    uint64_t cap,swap;
    __CPROVER_havoc_object(&cap);
    __CPROVER_havoc_object(&swap);
    const unsigned kind = peak_class(cap,swap,prior,start,now);
    const _Bool valid = cap == 268435456 && !swap && prior && prior <= now &&
                        start && start <= now && now <= cap;
    __CPROVER_assert((kind == 2) == (valid && prior < now), "duplex.peak_growth");
    __CPROVER_assert((kind == 1) == (valid && prior == now), "duplex.peak_held");
    __CPROVER_assert((kind == 0) == !valid, "duplex.peak_closed");
    const int balance = reconciled(n,prior,now);
    __CPROVER_assert(balance == (n <= 32 && prior == (uint64_t)n*2097152 +
                     (uint64_t)n*128*48 && now == (uint64_t)n*16), "duplex.balance");
    __CPROVER_assert(!balance || prior+now <= 67305984, "duplex.total");
    __CPROVER_assert(!balance || (!reconciled(n,prior+1,now) &&
                     !reconciled(n,prior,now+1)), "duplex.surplus");
    struct formal_meter fm;
    __CPROVER_havoc_object(&fm);
    const struct formal_meter old = fm;
    const uint32_t decision = formal_charge(&fm,g,budget,n,s,guard,lane,bytes);
    const int active = g == 1 && budget <= 21600000 && n >= old.last &&
        old.ctrl <= budget && old.data <= budget && !guard && s && (uint64_t)n+s < budget;
    const int allowed = active && bytes && ((!lane && bytes <= 1024 && old.ctrl <= n) ||
        (lane == 1 && bytes <= 16384 && old.data <= n));
    __CPROVER_assert((decision == 1) == allowed, "duplex.formal_send");
    __CPROVER_assert((decision == 2) == !active, "duplex.formal_close");
    __CPROVER_assert(!active || (fm.last == n &&
        fm.ctrl == (allowed && !lane ? n+1 : old.ctrl) &&
        fm.data == (allowed && lane ? n+1 : old.data)), "duplex.formal_commit");
    __CPROVER_assert(active || (fm.last == UINT32_MAX && fm.ctrl == UINT32_MAX &&
        fm.data == UINT32_MAX), "duplex.formal_latch");
    const uint32_t again = formal_charge(&fm,1,21600000,n,1,0,lane,bytes);
    __CPROVER_assert(decision != 2 || again == 2, "duplex.formal_closed");
    __CPROVER_assert(!allowed || !again, "duplex.formal_retry");
    const unsigned seconds = alarm_seconds(n);
    __CPROVER_assert(seconds && seconds <= 720, "duplex.alarm_bound");
    __CPROVER_assert(n == 8 || (trial_workload(n) == n &&
        seconds == (n < 3 ? 45u : 360u)), "duplex.original");
    __CPROVER_assert(n != 8 || (seconds == 720 && trial_workload(n) == 6),
                     "duplex.calibration");
    const unsigned path = observe_path(n,g);
    __CPROVER_assert((path == 1) == (n <= 1 && g == 1), "duplex.direct");
    __CPROVER_assert((path == 2) == ((!n || n == 2) && g == 2), "duplex.relay");
    __CPROVER_assert(path >= 1 && path <= 3, "duplex.path_range");
    __CPROVER_assert(path != 3 || observe_path(path,s) == 3, "duplex.path_sticky");
    const unsigned held = withheld_step(n,s,bytes,digest);
    __CPROVER_assert((held == 2) == (n == 1 && s == 514 && !bytes && digest == 1),
                     "duplex.metadata");
    __CPROVER_assert((held == 3) == (n == 2 && s == 514 && bytes == 2097152 && digest == 1),
                     "duplex.delivery");
    __CPROVER_assert(held != 3 || !withheld_step(held,g,lane,observed), "duplex.once");
    __CPROVER_assert(object_id((struct trial_key){g,514,2097152}) ==
                     object_id((struct trial_key){g,513,2097152}), "duplex.same_object");
    const int settled = held_balance(start,now,cap,swap);
    __CPROVER_assert(settled == (start == 2097152+128*48 && now == start &&
        cap == 64+4*16 && swap == cap), "duplex.held_balance");
    const unsigned action = slot_action(g,digest);
    __CPROVER_assert((action == 1) == (g == 1 && digest == 1), "duplex.slot_ok");
    __CPROVER_assert((action == 2) == (g == 1 && !digest), "duplex.slot_fault");
    const struct cf_completion checked = {cf_encode32(s),cf_encode32(CF_VERIFIED),
                                          cf_encode32(digest)};
    __CPROVER_assert(action != 2 || (!withheld_step(2,514,2097152,digest) &&
        !cf_consume(CF_RECEIVING,s,checked,1)), "duplex.slot_reject");
    const unsigned page = page_offset(g);
    __CPROVER_assert((page+4096 <= 2097152) == (g < 512), "duplex.page_range");
    __CPROVER_assert(g >= s || s >= 512 || page+4096 <= page_offset(s), "duplex.page_split");
    const struct trial_key current = {g,516,2097152};
    struct span_header previous = make_span(current,0);
    const unsigned fresh = propose_span(current,0,previous);
    previous.word[7] = cf_encode32(1);
    __CPROVER_assert(!g || fresh == 16384, "duplex.current_version");
    __CPROVER_assert(!propose_span(current,0,previous), "duplex.old_version");
    __CPROVER_assert(!end || cf_decode32(hdr.word[7]) == object_version(k.op),
                     "duplex.version_bound");
    const int replayed = old_content(g,n,s,guard,digest);
    __CPROVER_assert(replayed == (g == 516 && n == 2097152 && s == 1 &&
        guard == 1 && !digest), "duplex.replayed");
    __CPROVER_assert(!replayed || !finish_span(current,2080768,2097152,16384,digest),
                     "duplex.no_receipt");
    __CPROVER_assert(!old_content(g,n,s,guard,guard), "duplex.ambiguous");
    const int cut = cut_observed(g,n,prior,s);
    __CPROVER_assert(cut == (s == 1 && ((!g && n == 1048576 && prior == 1051648) ||
        (g == 1 && n == 1048575 && prior == 1051647))), "duplex.cut_offset");
    __CPROVER_assert(!cut || (!withheld_step(2,514,n,1) &&
        !cf_consume(CF_RECEIVING,3,(struct cf_completion){cf_encode32(3),
        cf_encode32(CF_VERIFIED),cf_encode32(0)},1)), "duplex.cut_reject");
    __CPROVER_assert(!cut || finish_span(current,1032192,1048576,n-1032192,0) ==
        (g ? 0u : 1u), "duplex.cut_progress");
    __CPROVER_assert(cut_marker(n,1) >= 128 && cut_marker(n,2) >= 128, "duplex.cut_high");
    __CPROVER_assert(cut_marker(n,1) != cut_marker(n,2), "duplex.cut_distinct");
    const unsigned reason = abort_class(n,g,s,start,now);
    __CPROVER_assert((reason == 1) == (n == CF_IDLE && !g && s == 1 &&
        !start && !now), "duplex.before");
    __CPROVER_assert((reason == 2) == (n == CF_PREPARED && !g && s == 1 &&
        start == 2103296 && now == 2103296), "duplex.prepared");
    const struct cf_completion aborted = {cf_encode32(n),cf_encode32(n),cf_encode32(0)};
    __CPROVER_assert(!reason || !cf_consume(n,n,aborted,1), "duplex.abort_stop");
    const unsigned promise = cf_decision(g,1,g,1,CF_PAIR_PREPARED,CF_PROMISE);
    const unsigned decision_settled = cf_decision(g,1,g,1,CF_PUBLISHED,CF_SETTLE);
    __CPROVER_assert(!g || cf_decision(g,1,g,1,promise,CF_QUERY) == CF_PROMISED, "duplex.lookup");
    __CPROVER_assert(!g || decision_settled == CF_PAIR_SETTLED, "duplex.release");
    __CPROVER_assert(cf_decision(g,1,g,1,decision_settled,CF_SETTLE) == decision_settled, "duplex.no_repeat");
    __CPROVER_assert(g == n || !cf_decision(g,1,n,1,s,CF_QUERY), "duplex.stale");
    const unsigned quarantine = retained_pair(g,n,s);
    __CPROVER_assert((quarantine == 1) == (g == 1 && n == 2 && s == 1), "duplex.promise_cut");
    __CPROVER_assert((quarantine == 2) == (g == 3 && n == 3 && s == 1), "duplex.publish_cut");
    __CPROVER_assert(!quarantine || (g < 4 && n < 4), "duplex.no_release");
    _Bool large_pool;
    __CPROVER_havoc_object(&large_pool);
    const unsigned slots = large_pool ? 1536u : 384u;
    const unsigned ref_full = full_ticket(slots,n,s);
    const struct cf_completion observed_full = {
        cf_encode32(full_ticket(slots,g,lane)),cf_encode32(lane),cf_encode32(1)};
    const unsigned advanced = cf_consume(s,ref_full,observed_full,bytes);
    __CPROVER_assert(!ref_full || (ref_full >= 2 && ref_full <= 12*slots+1), "duplex.sequence_bound");
    __CPROVER_assert(!advanced || (bytes == 1 && n == g && s == lane &&
        advanced == (s == 5 ? 2 : s+1)), "duplex.sequence_guard");
    __CPROVER_assert(!n || n >= 3*slots || full_ticket(slots,n,5)+1 == full_ticket(slots,n+1,2),
                     "duplex.sequence_next");
    const struct pool_key pool = {g,11,3,7,1,n,s,slots};
    const unsigned wire_id = pool_wire(slots,n,s);
    __CPROVER_assert(wire_id <= 5*slots && (!wire_id || pool_block(slots,n,s) < 2*slots), "duplex.pool_range");
    __CPROVER_assert(!wire_id || wire_id != pool_wire(slots,lane,bytes) ||
        (n == lane && s == bytes), "duplex.pool_unique");
    const unsigned pool_next = pool_end(pool,pos,hdr);
    const struct span_header expected_pool = pool_span(pool,pos);
    __CPROVER_assert(!pool_next || (wire_id && g && pos%16384 == 0 &&
        pool_next <= 2097152 && pool_next-pos == 16384), "duplex.pool_span");
    for (unsigned j=0; j<12; ++j)
        __CPROVER_assert(!pool_next || cf_decode32(expected_pool.word[j]) ==
            cf_decode32(hdr.word[j]), "duplex.pool_exact");
    __CPROVER_assert(!wire_id || !g || pos >= 2097152 || pos%16384 ||
        pool_end(pool,pos,expected_pool) == pos+16384, "duplex.pool_progress");
    const unsigned sparse = sparse_step(n,g,s);
    __CPROVER_assert(!sparse || (s == 1 && sparse == n+1 && n >= 1 && n <= 5), "duplex.sparse");
    __CPROVER_assert((sparse == 6) == (n == 5 && g == 769 && s == 1), "duplex.sparse_end");
    __CPROVER_assert(sparse || !sparse_step(sparse,g,1), "duplex.sparse_stop");
    const unsigned physical = locked_slot(g,n);
    __CPROVER_assert((physical < 392) == (g && g <= 2 && n < 3), "duplex.lock_range");
    __CPROVER_assert(physical >= 392 || physical != locked_slot(g,s) || n == s, "duplex.lock_unique");
    __CPROVER_assert(physical >= 392 || physical*2097152u+2097151u < 822083584u, "duplex.lock_fit");
    const unsigned fill_op = matched_fill(slots,n), swap_id = matched_swap(slots,n);
    __CPROVER_assert(n >= slots || (fill_op && fill_op <= slots && swap_id == slots+1+n),
                     "duplex.matched_range");
    __CPROVER_assert(n < slots || (!fill_op && !swap_id), "duplex.matched_invalid");
    __CPROVER_assert(n >= slots || (pool_block(slots,fill_op,1) == pool_block(slots,swap_id,2) &&
        pool_block(slots,swap_id,1) == n), "duplex.matched_block");
    __CPROVER_assert(!fill_op || matched_fill(slots,g) != fill_op || n == g, "duplex.matched_unique");
    const unsigned calibration = calibration_step(slots,n,g,s,lane);
    __CPROVER_assert(!calibration || ((n == 8 || n == 96) && g && g <= 2*n && lane == 1 &&
        calibration == g+1 && full_ticket(slots,g,5) == 4*g+1), "duplex.cal_progress");
    __CPROVER_assert((calibration == 193) == (n == 96 && g == 192 && s == slots+96 && lane == 1),
                     "duplex.cal_terminal");
    __CPROVER_assert(calibration || !calibration_step(slots,n,calibration,s,1), "duplex.cal_stop");
    __CPROVER_assert(session_alarm(n) == (n == 27 || n == 30 ? 1800u : seconds) &&
        session_alarm(n)+300 <= 7200, "duplex.cal_alarm");
    const unsigned profile = calibration_profile(n), gap = calibration_spacing(n);
    __CPROVER_assert(n == 31 || n == 32 ? !gap && profile+2 == n :
        gap == 1 && profile == n, "duplex.native_shape");
    __CPROVER_assert(session_alarm(profile)+300 <= 7200, "duplex.native_window");
    size_t pending, got;
    __CPROVER_havoc_object(&pending);
    __CPROVER_havoc_object(&got);
    __CPROVER_assert(gap || burst(gap,lane,pending) == pending, "duplex.native_request");
    const size_t request = burst(n,lane,pending);
    __CPROVER_assert(request <= pending && (!n || lane != 1 || request <= 4096) &&
        (lane || request == pending), "duplex.burst_bound");
    __CPROVER_assert(!got || got > request || (pending-got < pending &&
        got+(pending-got) == pending), "duplex.burst_progress");
    __CPROVER_assert(4*burst(1,1,16384) == 16384 && burst(1,1,48) == 48, "duplex.frame_exact");
    struct meter spaced = {.spaced=1};
    const unsigned first_send = charge(&spaced,n,1,bytes);
    const unsigned spacing = spaced.state.data;
    const unsigned ctrl_send = charge(&spaced,n,0,48);
    __CPROVER_assert(first_send != 1 || (ctrl_send == 1 && spacing == spaced.state.data),
                     "duplex.space_control");
    const unsigned second_send = charge(&spaced,g,1,48);
    __CPROVER_assert(first_send != 1 || second_send != 1 || (n < 7200000 && n+4 <= g),
                     "duplex.space_gap");
    __CPROVER_assert(first_send != 2 || second_send == 2, "duplex.space_closed");
    const unsigned offset = manifest_offset(slots,g,n);
    __CPROVER_assert((offset+32 <= 128*slots) == (g < 2*slots && (n == 1 || n == 2)),
                     "duplex.digest_extent");
    __CPROVER_assert(offset >= 128*slots || offset != manifest_offset(slots,s,lane) ||
        (g == s && n == lane), "duplex.digest_unique");
    const unsigned route_slot = full_slot(slots,g,n,s);
    __CPROVER_assert((route_slot < slots) == (g && g <= 2 && n <= 2 && s < slots),
                     "duplex.route_range");
    __CPROVER_assert(route_slot >= slots || route_slot*2097152u+2097152u <= slots*2097152u,
                     "duplex.route_extent");
    __CPROVER_assert(s >= slots || pool_block(slots,slots+1+full_slot(slots,1,2,s),2) == pool_block(slots,2*slots+1+s,1),
                     "duplex.route_return");
    const uint32_t work = trial_work(slots,g,n,s,lane);
    const uint64_t total = (slots == 384 ? 1ULL : 4ULL)*(36ULL*g+72ULL*n)+3ULL*s;
    const unsigned cap_ms = slots == 384 ? 21600000u : 18000000u;
    __CPROVER_assert((work > 0) == (g && n && s && total > 30000 &&
        total+lane <= cap_ms), "duplex.formal_fit");
    __CPROVER_assert(!work || work+30000ULL == total, "duplex.formal_work");
    __CPROVER_assert(trial_stall(g) <= 300000 && (!trial_stall(g) == (!g || g > 75000)),
        "duplex.formal_stall");
    struct meter timed = {.start=start,.window=g};
    const unsigned charged = window_charge(&timed,now,lane,bytes);
    __CPROVER_assert(charged != 1 || (g <= 18000000 && g > 30000 && now >= start &&
        now-start < g-30000 && lane <= 1 && bytes && bytes <= (lane ? 16384u : 1024u)),
        "duplex.window_permit");
    __CPROVER_assert(charged != 2 || window_charge(&timed,start,1,1) == 2, "duplex.window_stop");
    const size_t chunk = window_request(lane,pending);
    __CPROVER_assert(chunk <= pending && (lane != 1 || chunk <= 8192) &&
        (lane || chunk == pending), "duplex.even_extent");
    __CPROVER_assert(charged != 1 || lane != 1 ||
        (timed.formal.data == now-start+2 && timed.formal.data < g), "duplex.even_gap");
    const unsigned ack_id = credit_ack(n,s);
    __CPROVER_assert((ack_id != 0) == (n && n <= 7680 && s && s <= 2097152 && !(s%262144)) &&
        (!ack_id || (ack_id > 65536 && ack_id <= 126976)), "duplex.credit_range");
    __CPROVER_assert(!ack_id || ack_id != credit_ack(g,lane) || (n == g && s == lane),
                     "duplex.credit_unique");
    const unsigned half_id = half_ack(n,s);
    __CPROVER_assert((half_id != 0) == (n && n <= 7680 && s && s <= 2097152 && !(s%524288)) &&
        (!half_id || (half_id > 126976 && half_id <= 192512)), "duplex.half_range");
    __CPROVER_assert(!half_id || half_id != half_ack(g,lane) || (n == g && s == lane),
                     "duplex.half_unique");
    const size_t piece = credit_request(lane,pending);
    __CPROVER_assert(piece <= pending && (lane != 1 || piece <= 4096) &&
        (lane || piece == pending), "duplex.credit_size");
    struct meter fast = {.window=18000000,.credit=1};
    const unsigned accepted_credit = window_charge(&fast,now,1,4096);
    __CPROVER_assert(accepted_credit != 1 || (fast.formal.data == now+1 &&
        window_charge(&fast,now,1,4096) == 0), "duplex.credit_tick");
    const unsigned failure = trial_failure(slots,g,n);
    __CPROVER_assert((failure != 0) == (g && g <= 3*slots && n && n <= 8) &&
                     failure <= 24*slots, "duplex.fault_range");
    __CPROVER_assert(!failure || failure != trial_failure(slots,s,lane) ||
                     (s == g && lane == n), "duplex.fault_unique");
    uint64_t tx,rx;
    __CPROVER_havoc_object(&tx);
    __CPROVER_havoc_object(&rx);
    __CPROVER_assert(pool_fits(n,1) == (n && n <= 1536) &&
        pool_fits(n,0) == (n && n <= 3072), "duplex.loss_capacity");
    __CPROVER_assert(host_release_command(tx,n,s) == (tx == 3288334336ULL &&
        n == 1 && s == 82), "duplex.host_command");
    uint64_t free_before,free_after;
    __CPROVER_havoc_object(&free_before);
    __CPROVER_havoc_object(&free_after);
    __CPROVER_assert(host_return_observed(tx,rx,free_before,free_after) ==
        (tx >= 3221225472ULL && rx <= tx-3221225472ULL &&
        free_after >= 3221225472ULL && free_before <= free_after-3221225472ULL),
        "duplex.host_return");
    __CPROVER_assert(local_threshold(tx,rx) == (rx <= tx ||
        (rx-tx <= (tx/10 > 5000000 ? tx/10 : 5000000))), "duplex.local_threshold");
    const unsigned extent = replica_view_bytes(s,g,n,lane);
    __CPROVER_assert(extent == (s == 3 && g == 1 && n == 1 && lane == 1 ? 2097152u : 0u),
        "duplex.view_extent");
    __CPROVER_assert(!replica_view_bytes(cf_replica_stage(s,0),g,n,lane) &&
        cf_replica_stage(cf_replica_stage(s,0),lane) == 5, "duplex.view_frozen");
    __CPROVER_assert(scrub_due(tx,rx) == (rx >= 100000000ULL && rx-100000000ULL >= tx),
        "duplex.scrub_due");
    const unsigned action_code = integrity_action(g,n,s,lane,level,hot,move_id);
    __CPROVER_assert((action_code == 1) == (g == 1 && n == 2097152 && s == 2 && lane == 1),
        "duplex.integrity_delivery");
    __CPROVER_assert((action_code == 2) == (g == 1 && (n != 2097152 || s != 2 || lane != 1) &&
        level == 2 && hot == 1 && move_id == 1), "duplex.integrity_repair");
    __CPROVER_assert(g == 1 || !action_code, "duplex.integrity_directory");
    const unsigned withdrew = withdraw_version(g,n,s);
    __CPROVER_assert((withdrew != 0) == (s < 1536 &&
        ((g == 1 && n == 1537) || (g == 2 && n == 3073))), "duplex.withdraw_range");
    __CPROVER_assert(!withdrew || withdrew == g, "duplex.withdraw_version");
    const unsigned lost = lost_version(g,s,n,lane);
    __CPROVER_assert((lost == 1) == (g && s == g && n == 1537 && lane >= 1536 && lane < 3072),
                     "duplex.loss_extent");
    __CPROVER_assert(!g || !n || n > 1536 ||
        (lost_version(g,g,1537,pool_block(1536,n,1)) == pool_version(1536,n,1) &&
         !lost_version(g,g,1537,n-1)), "duplex.loss_sealed");
    __CPROVER_assert(page_present(tx) == ((tx & 0xff00000000000000ULL) ==
        0x8100000000000000ULL), "duplex.page_flags");
    const unsigned advance = page_advance(n,s);
    __CPROVER_assert((advance != 0) == (n <= 802304 && !(n%512) && s == 512) &&
        advance <= 802816 && !(advance%512), "duplex.page_scan");
    __CPROVER_assert(page_file_offset(tx,n) < INT64_MAX-4096, "duplex.page_offset");
    const unsigned pick = dependency_pick(slots,n,g);
    __CPROVER_assert((pick != 0) == (n < 2), "duplex.pick_valid");
    __CPROVER_assert(!pick || (pick > slots && pick <= 3*slots &&
        pool_version(slots,pick,2) == n+1 && pool_block(slots,pick,2) < 2*slots &&
        (pool_block(slots,pick,2) >= slots) == (n == 0)), "duplex.pick_target");
    const unsigned read_state = dependency_next(slots,n,g,s,tx,lane);
    __CPROVER_assert((read_state == 3) == (n == 2 && g == s && g > slots && g <= 3*slots &&
        tx == 2103296 && lane == 1), "duplex.read_commit");
    __CPROVER_assert(dependency_next(slots,1,g,s,0,lane) != 3 &&
        !dependency_next(slots,3,g,s,2103296,lane), "duplex.read_once");
    const unsigned dep = dependency_work(slots,n,s,g,lane);
    __CPROVER_assert(!dep || (dep+30000ULL+lane <= (slots == 1536 ? 18000000 : 7200000) &&
        dep+30000ULL == (slots == 1536 ? 144ULL : 36ULL)*(n+(uint64_t)s)+3ULL*g+180000), "duplex.read_window");
    const unsigned read_tag = read_ack(n,s);
    __CPROVER_assert(half_id ? read_tag == half_id+262144u && read_tag > 192512 &&
        read_tag <= 454656 : !read_tag, "duplex.read_tag");
    const unsigned audit = transfer_step(n,lane,s,g,tx,rx);
    __CPROVER_assert(!audit || (s == g && g && g <= 4608 && audit == g+1 &&
        (n == 384 || n == 1536) && g <= 3*n && (lane == 1 || lane == 2)), "duplex.audit_step");
    __CPROVER_assert(!audit || tx+rx == (g <= n ? 2103296u : 4206592u), "duplex.audit_sum");
    __CPROVER_assert(!transfer_step(n,lane,audit,g,tx,rx), "duplex.audit_replay");
    __CPROVER_assert(transfer_step(n,1,s,g,tx,rx) == transfer_step(n,2,s,g,rx,tx),
                     "duplex.audit_mirror");
#ifdef WITNESSES
    __CPROVER_cover(slots == 1536 && work && total+lane == 18000000);
    __CPROVER_cover(slots == 1536 && !work && total+lane == 18000001 && g && n && s);
    __CPROVER_cover(charged == 1 && now-start > 7200000 && lane == 1);
    __CPROVER_cover(charged == 1 && lane == 1 && bytes == 8192 && chunk == 8192);
    __CPROVER_cover(backed == 3288334336u);
    __CPROVER_cover(!backed && cf_pin_policy(host) && host.pages == 802816 &&
        host.touched == 802816 && host.tracked == 802815 && !host.unauthorized && !host.gaps);
    __CPROVER_cover(first == 512 && logical == 1023 && width_pages == 512);
    __CPROVER_cover(first == 511 && width_pages == 1);
    __CPROVER_cover(moved && pp.a.position == 786431 && pp.b.position == 786432);
    __CPROVER_cover(moved && pp.a.position == 1572863 && pp.b.position == 0);
    __CPROVER_cover(!moved && stop_move && cf_page_ready(pp.a,move_id) && cf_page_ready(pp.b,move_id));
    __CPROVER_cover(ch.level == 4 && level == 3);
    __CPROVER_cover(ch.level == 1 && level == 2 && gw.extra > gw.budget);
    __CPROVER_cover(ch.level && gw.cancelled && ch.blocked);
    __CPROVER_cover(ch.hot && gw.fetched == 536870912 && gw.useful == 402653184);
    __CPROVER_cover(advance == 802816 && page_present(tx));
    __CPROVER_cover(!advance && s == 511 && n == 802304);
    __CPROVER_cover(logical == 4 && trace_req.bytes == 2);
    __CPROVER_cover(logical == 6 && width_pages == 640 && trace_req.address >= 2097152);
    __CPROVER_cover(logical == 7 && width_pages == 1279 && trace_req.write);
    __CPROVER_cover(tx == 1000000 && rx == 6000000 && local_threshold(tx,rx));
    __CPROVER_cover(tx == 60000000 && rx == 66000001 && !local_threshold(tx,rx));
    __CPROVER_cover(host_release_command(tx,n,s));
    __CPROVER_cover(host_return_observed(tx,rx,free_before,free_after));
    __CPROVER_cover(extent == 2097152);
    __CPROVER_cover(!extent && s == 5 && g == 1 && n == 1 && lane == 1);
    __CPROVER_cover(scrub_due(tx,rx) && rx-tx == 100000000ULL);
    __CPROVER_cover(!scrub_due(tx,rx) && rx >= tx && rx-tx == 99999999ULL);
    __CPROVER_cover(action_code == 1 && !level);
    __CPROVER_cover(action_code == 2 && n == 2093056);
    __CPROVER_cover(!action_code && g == 1 && level == 2 && !hot && move_id == 1);
    __CPROVER_cover(withdrew == 1 && !s);
    __CPROVER_cover(withdrew == 2 && s == 1535);
    __CPROVER_cover(lost && lane == 1536);
    __CPROVER_cover(lost && lane == 3071);
    __CPROVER_cover(!lost && lane == 1536 && g && g != s && n == 1537);
    __CPROVER_cover(half_id == 131074);
    __CPROVER_cover(half_id == 192512);
    __CPROVER_cover(ack_id == 65537);
    __CPROVER_cover(ack_id == 126976);
    __CPROVER_cover(accepted_credit == 1 && piece == 4096);
    __CPROVER_cover(read_tag == 454656);
    __CPROVER_cover(pick == 4608);
    __CPROVER_cover(slots == 1536 && dep && dep+30000ULL+lane == 18000000);
    __CPROVER_cover(pick == 385);
    __CPROVER_cover(pick == 1152);
    __CPROVER_cover(read_state == 3);
    __CPROVER_cover(slots == 384 && dep && dep+30000ULL+lane == 7200000);
    __CPROVER_cover(audit == 1153 && n == 384);
    __CPROVER_cover(audit == 4609 && n == 1536);
    __CPROVER_cover(audit && !tx && rx == 2103296);
    __CPROVER_cover(!gap && profile == 29 && session_alarm(profile) == 360);
    __CPROVER_cover(!gap && profile == 30 && session_alarm(profile) == 1800);
    __CPROVER_cover(offset == 49120);
    __CPROVER_cover(slots == 384 && offset == 49152);
    __CPROVER_cover(slots == 1536 && offset == 196576);
    __CPROVER_cover(slots == 1536 && calibration == 193);
    __CPROVER_cover(n == 1 && lane == 1 && pending == 16384 && request == 4096 && got == 1);
    __CPROVER_cover(n == 1 && !lane && pending == 8192 && request == pending);
    __CPROVER_cover(first_send == 1 && g == n+4 && second_send == 1);
    __CPROVER_cover(first_send == 1 && g == n+3 && !second_send);
    __CPROVER_cover(slots == 384 && calibration == 193);
    __CPROVER_cover(n == 8 && calibration == 17);
    __CPROVER_cover(n == 95 && fill_op == 93 && swap_id == 480);
    __CPROVER_cover(n == 383 && swap_id == 768);
    __CPROVER_cover(physical == 383);
    __CPROVER_cover(physical == 384);
    __CPROVER_cover(sparse == 6);
    __CPROVER_cover(n == 5 && g == 388 && s == 1 && !sparse);
    __CPROVER_cover(wire_id == 7680 && pool_next == 2097152);
    __CPROVER_cover(slots == 1536 && n == 1535 && fill_op);
    __CPROVER_cover(wire_id == 1 && pool_next == 16384);
    __CPROVER_cover(slots == 384 && wire_id == 1920 && pool_next == 2097152);
    __CPROVER_cover(ref_full == 18433 && advanced == CF_IDLE);
    __CPROVER_cover(slots == 384 && ref_full == 4609 && advanced == CF_IDLE);
    __CPROVER_cover(n == 769 && s == 2 && g == 385 && lane == 2 && bytes == 1 && !advanced);
    __CPROVER_cover(quarantine == 1);
    __CPROVER_cover(quarantine == 2);
    __CPROVER_cover(promise == CF_PROMISED);
    __CPROVER_cover(decision_settled == CF_PAIR_SETTLED);
    __CPROVER_cover(reason == 1);
    __CPROVER_cover(reason == 2);
    __CPROVER_cover(cut && g == 0);
    __CPROVER_cover(cut && g == 1);
    __CPROVER_cover(replayed);
    __CPROVER_cover(fresh == 16384 && g == 6);
    __CPROVER_cover(g == 511 && page == 2093056);
    __CPROVER_cover(g == UINT32_MAX && page == 2097152);
    __CPROVER_cover(action == 2 && s == 3);
    __CPROVER_cover(action == 1 && s == 3);
    __CPROVER_cover(!action && !g && !digest);
    __CPROVER_cover(settled);
    __CPROVER_cover(held == 2);
    __CPROVER_cover(held == 3);
    __CPROVER_cover(!held && n == 2 && s == 514 && bytes == 1048576 && digest == 1);
    __CPROVER_cover(n == 1 && g == 2 && observe_path(path,1) == 3);
    __CPROVER_cover(n == 2 && g == 2 && path == 2);
    __CPROVER_cover(seconds == 720 && trial_workload(n) == 6);
    __CPROVER_cover(seconds == 360 && trial_workload(n) == 6);
    __CPROVER_cover(allowed && n > 7200000 && !lane);
    __CPROVER_cover(allowed && lane && bytes == 16384);
    __CPROVER_cover(active && !decision && lane == 1 && bytes == 1 && old.data > n);
    __CPROVER_cover(decision == 2 && guard && again == 2);
    __CPROVER_cover(balance && n == 32);
    __CPROVER_cover(balance && !n);
    __CPROVER_cover(kind == 2 && now == cap);
    __CPROVER_cover(kind == 1 && start < now);
    __CPROVER_cover(sum == UINT64_MAX-1 && now > start);
    __CPROVER_cover(sum == UINT64_MAX && now > start && prior < UINT64_MAX);
    __CPROVER_cover(next == 2 && req == 385);
    __CPROVER_cover(beat == 24);
    __CPROVER_cover(phase == 7);
    __CPROVER_cover(phase == 5);
    __CPROVER_cover(op == 129);
    __CPROVER_cover(op == 320);
    __CPROVER_cover(result == 1 && observed == 16384);
    __CPROVER_cover(result == 2 && k.total == 2097152);
    __CPROVER_cover(permit == 1 && bytes == 16384);
    __CPROVER_cover(permit == 1 && bytes == 1024 && !lane);
    __CPROVER_cover(left == 1 && now == UINT64_MAX);
    __CPROVER_cover(!left && now > start && now-start == budget);
    __CPROVER_cover(idle == CF_IDLE);
    __CPROVER_cover(!idle && ok && n == 1 && hello == 1 && !guard);
    __CPROVER_cover(ok && n == 1 && s == 1);
    __CPROVER_cover(ok && n == 200 && s == 2);
    __CPROVER_cover(!ok && same && !g);
    __CPROVER_cover(!ok && same && n == 201);
    __CPROVER_cover(!ok && possible && !same);
    __CPROVER_cover(!ok && same && !s);
#endif
}
