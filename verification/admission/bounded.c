// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_page_guard.h"
#include "cf_provider_loss.h"
#include "cf_replica.h"
#include "cf_view_span.h"
void check_admission(void)
{
    struct cf_admission v;
    __CPROVER_havoc_object(&v);
    const uint32_t ok = cf_admit(v);
    __CPROVER_assert(ok <= 1, "admission.range");
    __CPROVER_assert(!ok || ((v.actor == 1 || v.actor == 2) && v.session &&
        v.session == v.claimed && v.now < v.expiry && v.authorized == 1), "admission.session");
    __CPROVER_assert(!ok || (v.live == 1 && v.policy && v.policy == v.revision &&
        v.approved && v.approved == v.image && !v.changes), "admission.slot");
    __CPROVER_assert(!ok || (v.origin && v.target && v.input <= 1 && v.ancestors <= 1 &&
        (v.origin == v.target || (v.input && v.ancestors))), "admission.route");
    __CPROVER_assert(!ok || (v.output <= v.input && v.output <= v.ancestors), "admission.derived");
    __CPROVER_assert(!ok || (v.bytes && v.used < v.ceiling &&
        v.bytes <= UINT64_MAX-v.used && v.used+v.bytes <= v.ceiling), "admission.bytes");
    const uint32_t width = cf_remote_page_width(v);
    __CPROVER_assert(width == ((ok && v.origin != v.target && v.bytes == 4096) ? 4096u : 0u),
                     "admission.page");
    __CPROVER_assert(!width || (v.input == 1 && v.ancestors == 1), "admission.silent");
    uint32_t k,e,g,h,n,b,t;
    __CPROVER_havoc_object(&k);
    __CPROVER_havoc_object(&e);
    __CPROVER_havoc_object(&g);
    __CPROVER_havoc_object(&h);
    __CPROVER_havoc_object(&n);
    __CPROVER_havoc_object(&b);
    __CPROVER_havoc_object(&t);
    const uint32_t policy = cf_single_copy(k,e);
    const uint32_t next = cf_rebuild_attempt(k,e,g,h);
    const struct cf_lost_range loss = cf_lost_block(g,h,n,b,t);
    __CPROVER_assert(policy == (k == 1 && e == 15 ? 1u : k == 2 && e == 16 ? 2u : 0u),
                     "admission.protection");
    __CPROVER_assert(next == (policy == 1 && g && h > g ? h : 0u), "admission.restart");
    __CPROVER_assert((loss.length != 0) == (g && g == h && (n == 768 || n == 3072) &&
                     b < n && t), "admission.loss");
    __CPROVER_assert(!loss.length || (loss.version == t && loss.offset == b*2097152ULL &&
                     loss.length == 2097152 && loss.offset+loss.length <= n*2097152ULL),
                     "admission.span");
    __CPROVER_assert(loss.length || (!loss.offset && !loss.version), "admission.empty");
    const struct cf_lost_range confirmed = cf_confirmed_loss(g,h,n,b,k,t,e);
    __CPROVER_assert(confirmed.length == ((k == b && t == e) ? loss.length : 0) &&
        (!confirmed.length || (confirmed.offset == loss.offset && confirmed.version == t)),
        "admission.identity");
    const uint32_t action = cf_replica(g,h,n,b,k,t,e);
    __CPROVER_assert((action == CF_DELIVER) == (g == 1 && h == 1 && n == 1 && k),
                     "admission.deliver");
    __CPROVER_assert((action == CF_RETRANSMIT) == (g == 1 && h == 1 && !n && b == 1 &&
                     k && k == t && e == 1), "admission.repair");
    __CPROVER_assert(action <= 2 && (n || action != CF_DELIVER), "admission.isolate");
    const unsigned stage = cf_replica_stage(g,h);
    __CPROVER_assert((stage < 5) == (g < 4 && h == 1), "admission.stage");
    __CPROVER_assert(stage != 5 || cf_replica_stage(stage,1) == 5, "admission.quarantine");
    const uint64_t size = v.ceiling, offset = v.used, length = v.bytes;
    const uint32_t span = cf_view_span(size,offset,length,k,e);
    const int fits = offset <= size && length <= size-offset;
    __CPROVER_assert((span == CF_VIEW_INVALID) == !fits, "admission.invalid");
    __CPROVER_assert((span == CF_VIEW_DONE) == (fits && !length), "admission.done");
    __CPROVER_assert((span == CF_VIEW_BUSY) == (fits && length && (k || !e)), "admission.busy");
    __CPROVER_assert(span <= CF_VIEW_DONE, "admission.code");
    if (span && span <= CF_VIEW_BLOCK) {
        const uint64_t end = offset % 2097152 + span;
        __CPROVER_assert(end <= 2097152 && (span == length || end == 2097152), "admission.boundary");
        __CPROVER_assert(span <= length && offset+span <= size && length-span < length &&
            offset+span+(length-span) == offset+length, "admission.prefix");
    }
#ifdef WITNESSES
    __CPROVER_cover(span == 1 && length > 1);
    __CPROVER_cover(span == CF_VIEW_BLOCK);
    __CPROVER_cover(span == CF_VIEW_DONE && offset == size);
    __CPROVER_cover(span == CF_VIEW_BUSY && !k && !e);
    __CPROVER_cover(span == CF_VIEW_BUSY && k && e);
    __CPROVER_cover(!span && length == UINT64_MAX && offset == 1);
    __CPROVER_cover(action == CF_RETRANSMIT);
    __CPROVER_cover(action == CF_DELIVER);
    __CPROVER_cover(!action && g == 1 && h == 1 && !n && b == 1 && k == 2 && t == 1 && e == 1);
    __CPROVER_cover(loss.length && b == 3071);
    __CPROVER_cover(loss.length && b == 767 && n == 768);
    __CPROVER_cover(next && g == 1 && h == 2);
    __CPROVER_cover(!policy && k == 4 && e == 16);
    __CPROVER_cover(width == 4096);
    __CPROVER_cover(!width && !v.input && v.ancestors == 1 && v.origin != v.target && v.bytes == 4096);
    __CPROVER_cover(!width && v.input == 1 && !v.ancestors && v.origin != v.target && v.bytes == 4096);
    __CPROVER_cover(ok && v.actor == 1 && v.origin != v.target);
    __CPROVER_cover(ok && v.actor == 2 && v.origin == v.target && !v.input);
    __CPROVER_cover(ok && v.bytes == UINT64_MAX);
    __CPROVER_cover(!ok && v.now == v.expiry);
    __CPROVER_cover(!ok && v.used == UINT64_MAX && v.bytes == 1);
    __CPROVER_cover(!ok && !v.ancestors && v.output);
#endif
}
