// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_PAGE_TRANSPORT_H
#define CF_PAGE_TRANSPORT_H
#include "cf_grain.h"
#include "cf_page_pair.h"
#include "page_fixture.h"

/* Synthetic oracle storage is separate from the live local half. */
struct page_trial {
    unsigned char local[512][4096], out[512][4096], in[512][4096];
    unsigned char oracle[1024][4096], used[1024][512], imported[1024];
    struct cf_page map[1024];
    unsigned versions[1024], ids[512];
    uint64_t elapsed[256];
};
_Static_assert(sizeof(struct page_trial) < 12*1024*1024, "fixture limit");

static int local_page_ok(const struct page_trial *a, unsigned role, unsigned i)
{
    const struct cf_page e = a->map[i];
    const unsigned pos = compact_page(e.position);
    return pos < 1024 && e.version == a->versions[i] &&
        (pos/512+1 != role || !memcmp(a->local[pos%512],a->oracle[i],4096));
}

static int page_trip(struct swap_trial *t, struct deadline d, struct page_trial *a,
                     unsigned start, unsigned width, unsigned seq, struct cf_grain_window *w)
{
    unsigned count = 0;
    const unsigned role = t->role;
    for (unsigned i=start; i<start+width; ++i) {
        if (a->map[i].position < 786432) continue;
        const unsigned j = mate_page(i), src = role == 1 ? j : i;
        if (count >= 512 || !local_page_ok(a,role,i) || !local_page_ok(a,role,j) ||
            a->map[j].position >= 786432) return 0;
        a->ids[count] = i;
        memcpy(a->out[count],a->local[compact_page(a->map[src].position)%512],4096);
        ++count;
    }
    if (!count || !seq) return 0;
    const unsigned bytes = count*4096;
    for (unsigned sender=1; sender<=2; ++sender) {
        const int tx = role == sender;
        const struct ping want = packet(t->generation,seq,sender,bytes);
        struct ping frame = want;
        const int fd = tx ? t->f.dw : t->f.dr;
        if (!channels_open(t->f) || !io(d,t->meter,1,fd,&frame,sizeof frame,tx) ||
            memcmp(&frame,&want,sizeof frame) || !io(d,t->meter,1,fd,tx ?
            (void *)&a->out : (void *)&a->in,bytes,tx)) return 0;
    }
    for (unsigned k=0; k<count; ++k) {
        const unsigned i = a->ids[k], src = role == 1 ? i : mate_page(i);
        if (memcmp(a->in[k],a->oracle[src],4096)) return 0;
    }
    if (!hold_signal(t,d,seq,1,41) || !hold_signal(t,d,seq,2,41)) return 0;
    for (unsigned k=0; k<count; ++k) {
        const unsigned i = a->ids[k], j = mate_page(i);
        struct cf_page_pair pair = {a->map[i],a->map[j]};
        pair.a.pending = pair.b.pending = seq;
        const struct cf_page_pair next = cf_page_exchange(pair,seq,1,0);
        if (next.a.position != pair.b.position || next.b.position != pair.a.position) return 0;
        a->map[i] = next.a;
        a->map[j] = next.b;
        const unsigned pos = compact_page(role == 1 ? next.a.position : next.b.position);
        if (pos >= 1024 || pos/512+1 != role) return 0;
        memcpy(a->local[pos%512],a->in[k],4096);
        if (!local_page_ok(a,role,i) || !local_page_ok(a,role,j)) return 0;
        a->imported[i] = 1;
        a->imported[j] = 0;
        memset(a->used[i],0,512);
    }
    explicit_bzero(a->out,bytes);
    explicit_bzero(a->in,bytes);
    ++w->trips;
    w->fetched += bytes;
    return 1;
}

static int page_transport(struct swap_trial *t, unsigned char *base, struct deadline d, unsigned fixed)
{
    struct page_trial *a = (void *)base;
    const unsigned role = t->role;
    uint64_t payload = 0, trips = 0;
    for (unsigned trace=0; trace<8; ++trace) {
        for (unsigned i=0; i<1024; ++i) {
            a->map[i] = (struct cf_page){i < 512 ? i : i-512+786432,1,1,0,trace == 7 ? 3u : 1u,1,0,0};
            a->versions[i] = 1;
            for (unsigned j=0; j<4096; ++j)
                a->oracle[i][j] = (unsigned char)((i*29+j*17+i/256)%251);
            if (i/512+1 == role) memcpy(a->local[i%512],a->oracle[i],4096);
        }
        unsigned level = fixed ? fixed : 2, hot = 0;
        for (unsigned window=0; window<5; ++window) {
            struct cf_grain_window w = {.budget=524288};
            const unsigned width = cf_grain_bytes(level)/4096;
            memset(a->imported,0,sizeof a->imported);
            unsigned reads = 0, writes = 0;
            for (unsigned n=window*256; n<(window+1)*256; ++n) {
                uint64_t before, after;
                if (!sample_ns(&before)) return 0;
                const struct page_request r = page_trace(trace,n);
                unsigned pos = r.address, left = r.bytes, part = 0;
                while (left) {
                    const unsigned i = pos/4096, off = pos%4096, len = page_span(pos,left);
                    const unsigned start = first_page(i,width);
                    if (!len || start >= 1024 || !local_page_ok(a,role,i)) return 0;
                    if (a->map[i].position >= 786432 &&
                        !page_trip(t,d,a,start,width,page_ticket(trace,n,part),&w)) return 0;
                    const unsigned slot = a->map[i].position;
                    if (slot >= 512 || !local_page_ok(a,role,i)) return 0;
                    if (a->imported[i]) {
                        for (unsigned j=off; j<off+len; ++j) {
                            const unsigned char mask = (unsigned char)(1u << (j%8));
                            if (!(a->used[i][j/8] & mask)) ++w.useful;
                            a->used[i][j/8] |= mask;
                        }
                    }
                    if (r.write) {
                        if (len != 1) return 0;
                        if (role == 1) a->local[slot][off] = (unsigned char)(n+pos);
                        a->oracle[i][off] = (unsigned char)(n+pos);
                        a->map[i].flags = 3;
                        ++a->map[i].version;
                        ++a->versions[i];
                        writes += len;
                    } else {
                        if (role == 1 && memcmp(a->local[slot]+off,a->oracle[i]+off,len)) return 0;
                        reads += len;
                    }
                    if (!local_page_ok(a,role,i) || (i && !local_page_ok(a,role,i-1)) ||
                        (i+1 < 1024 && !local_page_ok(a,role,i+1))) return 0;
                    ++part;
                    pos += len;
                    left -= len;
                }
                if (!sample_ns(&after) || after < before) return 0;
                const uint64_t ns = after-before;
                unsigned k = w.completed++;
                while (k && a->elapsed[k-1] > ns) {
                    a->elapsed[k] = a->elapsed[k-1];
                    --k;
                }
                a->elapsed[k] = ns;
            }
            for (unsigned i=0; i<1024; ++i) if (!local_page_ok(a,role,i)) return 0;
            if (w.useful > w.fetched) return 0;
            w.extra = w.fetched-w.useful;
            w.saved = trace < 2 && level < 4 ? w.trips/2 : 0;
            const unsigned previous = level;
            if (!fixed && w.fetched) {
                const struct cf_grain_choice next = cf_grain_step(level,hot,w);
                if (!next.level || next.blocked) return 0;
                level = next.level;
                hot = next.hot;
            } else hot = 0;
            trips += w.trips;
            payload += w.fetched;
            if (printf("paired %u %u %u %u %u %u %u %u %u %u %u %" PRIu64 " %" PRIu64 " %" PRIu64 "\n",
                fixed,trace,window,previous,level,reads,writes,w.fetched,w.useful,w.trips,w.saved,
                a->elapsed[127],a->elapsed[243],a->elapsed[253]) < 0 || fflush(stdout)) return 0;
        }
    }
    const struct meter *m = t->meter;
    return m->bytes[0] == 3264+16*trips && m->received[0] == m->bytes[0] &&
        m->bytes[1] == 3248+payload+16*trips && m->received[1] == m->bytes[1];
}
#endif
