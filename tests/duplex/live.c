// SPDX-License-Identifier: AGPL-3.0-only
#include "live.h"
#include "object.h"
#include <stdio.h>
#include "cf_grain.h"
#include "cf_backing.h"
#include "cf_page_pair.h"
#include <string.h>

static int page_trace(void)
{
    struct cf_page pages[3] = {{0,3,5,0,1,1,1,7},{1,1,1,0,1,1,0,0},{786432,8,3,0,3,1,2,7}};
    const struct cf_page_pair before = {pages[0],pages[2]};
    struct cf_page_pair after = cf_page_exchange(before,7,1,1);
    if (memcmp(&before,&after,sizeof before)) return 1;
    pages[1].version++;
    pages[1].flags = 3;
    after = cf_page_exchange(before,7,1,0);
    pages[0] = after.a;
    pages[2] = after.b;
    const struct cf_page_pair replay = cf_page_exchange(after,7,1,0);
    return memcmp(&replay,&after,sizeof after) || pages[0].position != 786432 ||
        pages[2].position || pages[0].epoch != 9 || pages[2].epoch != 9 ||
        pages[1].version != 2 || pages[1].flags != 3 || pages[1].position != 1 ||
        pages[0].version != 5 || pages[2].version != 3;
}

static int grain_trace(void)
{
    struct cf_grain_window w = {256,768,1024,256,256,4,1,0,0,0,100};
    struct cf_grain_choice a = cf_grain_step(2,0,w);
    if (cf_grain_bytes(a.level) != 65536 || !a.hot) return 1;
    w.busy = 1;
    struct cf_grain_choice b = cf_grain_step(a.level,a.hot,w);
    if (!b.blocked || b.level != 2 || b.prefetch || b.hot) return 1;
    w.busy = 0;
    b = cf_grain_step(a.level,a.hot,w);
    if (cf_grain_bytes(b.level) != 262144 || b.hot) return 1;
    w.useful = 256;
    if (cf_grain_step(b.level,b.hot,w).level != 3) return 1;
    w.useful = 255;
    w.cancelled = 1;
    if (cf_grain_step(3,0,w).level != 3) return 1;
    w.cancelled = 0;
    w.pressure = 1;
    a = cf_grain_step(3,0,w);
    if (a.level != 2 || a.prefetch) return 1;
    w.useful = 1024;
    w.extra = 257;
    if (cf_grain_step(2,1,w).level != 1) return 1;
    w.completed = 255;
    return cf_grain_step(2,1,w).level != 0;
}

int main(void)
{
    struct cf_backing host = {1,1,1,1,0,0,0,0,0};
    if (!cf_pin_policy(host) || cf_backed_bytes(host)) return 1;
    host.pages = host.touched = host.tracked = 802816;
    if (cf_backed_bytes(host) != 3288334336u) return 1;
    --host.tracked;
    if (cf_backed_bytes(host)) return 1;
    ++host.tracked;
    host.matched = 0;
    if (cf_backed_bytes(host)) return 1;
    host.matched = 1;
    host.gaps = 1;
    if (cf_backed_bytes(host)) return 1;
    host.gaps = 0;
    host.pinned = 0;
    if (cf_backed_bytes(host)) return 1;
    if (page_trace() || grain_trace()) return 1;
    for (unsigned h=0; h<2; ++h)
        for (unsigned x=0; x<2; ++x)
            for (unsigned g=0; g<2; ++g)
                if (printf("%u\n",cf_consume(CF_BINDING,1,binding_ticket(h!=0,x!=0),g)) < 0) return 1;
    const uint64_t samples[] = {0,1,2,2999,3000,3001,3002};
    for (unsigned i=0; i<7; ++i)
        if (printf("%u\n",remaining(1,samples[i],3000)) < 0) return 1;
    const unsigned times[] = {5,5,5,6,5,7};
    const unsigned lanes[] = {0,1,1,1,0,1};
    struct meter m = {.start=5,.previous=5};
    for (unsigned i=0; i<6; ++i)
        if (printf("%u\n",charge(&m,times[i],lanes[i],i<2 ? 48u : 16u)) < 0) return 1;
    struct meter windowed = {.start=1,.window=18000000};
    if (trial_work(1536,40000,40000,160000,240000) != 17730000 ||
        trial_work(1536,40000,40000,160000,240001) ||
        window_request(1,16384) != 8192 ||
        window_charge(&windowed,7200002,1,8192) != 1 ||
        window_charge(&windowed,7200002,1,1) ||
        window_charge(&windowed,7200002,0,1) != 1 ||
        window_charge(&windowed,7200003,1,48) ||
        window_charge(&windowed,7200004,1,48) != 1 ||
        window_charge(&windowed,17970001,0,1) != 2 ||
        window_charge(&windowed,7200003,1,1) != 2) return 1;
    struct meter credited = {.window=18000000,.credit=1};
    if (credit_request(1,16384) != 4096 || credit_request(1,48) != 48 ||
        window_charge(&credited,1,1,4096) != 1 || window_charge(&credited,1,1,48) ||
        window_charge(&credited,2,1,4096) != 1) return 1;
    unsigned tag = 65536;
    for (unsigned id=1; id<=7680; ++id) {
        for (unsigned end=262144; end<=2097152; end+=262144) {
            const unsigned half = half_ack(id,end);
            if (read_ack(id,end) != (half ? half+262144u : 0u)) return 1;
            if (half_ack(id,end-1) || half_ack(id,end+1) ||
                half != (end%524288 ? 0u : 65537u+tag)) return 1;
            if (credit_ack(id,end) != ++tag || credit_ack(id,end-1) || credit_ack(id,end+1))
                return 1;
        }
    }
    if (tag != 126976 || credit_ack(7681,262144)) return 1;
    const unsigned seq[] = {1,2,3,199,200};
    for (unsigned i=0; i<5; ++i)
        if (printf("%u\n",reply_bytes(seq[i])) < 0) return 1;
    const unsigned totals[] = {8192,65536,262144,2097152};
    for (unsigned i=0; i<4; ++i) {
        const struct trial_key key = {6,1,totals[i]};
        const unsigned positions[] = {0,key.total-1,key.total};
        for (unsigned j=0; j<3; ++j) {
            const unsigned pos = positions[j], count = span_width(key.total,pos);
            const unsigned end = propose_span(key,pos,make_span(key,pos));
            if (printf("%u\n",finish_span(key,pos,end,count,pos+count==key.total)) < 0) return 1;
        }
    }
    for (unsigned mode=1; mode<=3; ++mode)
        for (unsigned s=1; s<=2; ++s)
            if (printf("%d\n",active_flow(mode,s)) < 0) return 1;
    for (unsigned r=0; r<3; ++r)
        for (unsigned s=1; s<=2; ++s)
            for (unsigned i=0; i<32; i+=31)
                if (printf("%u\n",flow_op(r,s,i)) < 0) return 1;
    const unsigned ticks[] = {0,9999,10000,29999,30000};
    for (unsigned b=0; b<2; ++b)
        for (unsigned j=0; j<5; ++j)
            if (printf("%u\n",remaining(0,ticks[j],object_budget(b!=0))) < 0) return 1;
    for (unsigned p=0; p<8; ++p)
        if (printf("%u\n",swap_step(p,p+1,96,96,1,1)) < 0) return 1;
    const unsigned commits[] = {0,1,2,95,96};
    for (unsigned j=0; j<5; ++j)
        if (printf("%u\n",swap_source(commits[j],1)-1) < 0) return 1;
    for (unsigned s=1; s<=2; ++s)
        if (printf("%u\n",swap_op(96,s)) < 0) return 1;
    const unsigned beats[] = {0,1,5001,30000,30001};
    for (unsigned i=0; i<5; ++i)
        for (unsigned r=0; r<=1; ++r)
            if (printf("%u\n",renew(1,beats[i],13,13,1,1,r)) < 0) return 1;
    for (unsigned i=24; i<=25; ++i)
        if (printf("%u\n",renew(1,5001,i,i,1,1,0)) < 0) return 1;
    const unsigned ids[] = {0,1,2,96,97};
    for (unsigned i=0; i<5; ++i)
        for (unsigned e=2; e<=5; ++e)
            if (printf("%u\n",supervisor_ticket(ids[i],e)) < 0) return 1;
    struct formal_meter fm = {0};
    const unsigned formal_ticks[] = {7200001,7200001,7200001,7200002,7200002,7200003};
    const unsigned channels[] = {0,0,1,1,0,1};
    for (unsigned i=0; i<6; ++i) {
        const unsigned result = formal_charge(&fm,1,18000000,formal_ticks[i],30000,
                                              i == 4,channels[i],1024);
        if (printf("%u %u %u %u\n",result,fm.last,fm.ctrl,fm.data) < 0) return 1;
    }
    for (unsigned mode=0; mode<=8; ++mode)
        if (printf("%u %u\n",trial_workload(mode),alarm_seconds(mode)) < 0) return 1;
    const unsigned paths[][3] = {{1,2,1},{2,2,2},{1,0,1},{1,1,1}};
    for (unsigned i=0; i<4; ++i) {
        unsigned path = 0;
        for (unsigned j=0; j<3; ++j) path = observe_path(path,paths[i][j]);
        if (printf("%u\n",path) < 0) return 1;
    }
    const unsigned withheld[][4] = {
        {1,514,0,1},{2,514,0,1},{2,514,1048576,1},{2,513,2097152,1},
        {2,514,2097152,0},{2,514,2097152,1},{3,514,2097152,1},{0,514,2097152,1}
    };
    for (unsigned i=0; i<8; ++i) {
        const unsigned *v = withheld[i];
        if (printf("%u\n",withheld_step(v[0],v[1],v[2],v[3])) < 0) return 1;
    }
    for (unsigned h=0; h<=2; ++h)
        for (unsigned same=0; same<=2; ++same)
            if (printf("%u\n",slot_action(h,same)) < 0) return 1;
    const unsigned pages[] = {0,1,511,512,UINT32_MAX};
    for (unsigned i=0; i<5; ++i)
        if (printf("%u\n",page_offset(pages[i])) < 0) return 1;
    for (unsigned op=513; op<=517; ++op)
        if (printf("%u\n",object_version(op)) < 0) return 1;
    const unsigned contents[][4] = {
        {2097152,1,1,0},{2097152,1,0,1},{2097152,1,1,1},
        {2097152,0,1,0},{2097151,1,1,0},{2097152,1,0,0}
    };
    for (unsigned i=0; i<6; ++i) {
        const unsigned *v = contents[i];
        if (printf("%d\n",old_content(516,v[0],v[1],v[2],v[3])) < 0) return 1;
    }
    const unsigned cuts[][4] = {
        {0,1048576,1051648,1},{1,1048575,1051647,1},{0,1048576,1051648,0},
        {0,1048575,1051647,1},{1,1048575,1051648,1},{2,0,3072,1}
    };
    for (unsigned i=0; i<6; ++i) {
        const unsigned *v = cuts[i];
        if (printf("%d\n",cut_observed(v[0],v[1],v[2],v[3])) < 0) return 1;
    }
    const unsigned aborted[][5] = {
        {2,0,1,0,0},{4,0,1,2103296,2103296},{4,1,1,2103296,2103296},
        {4,0,0,2103296,2103296},{4,0,1,2103296,2103295},{3,0,1,0,0}
    };
    for (unsigned i=0; i<6; ++i) {
        const unsigned *v = aborted[i];
        if (printf("%u\n",abort_class(v[0],v[1],v[2],v[3],v[4])) < 0) return 1;
    }
    const unsigned actions[][4] = {{1,4,2,3},{1,2,3,3}};
    for (unsigned i=0; i<2; ++i) {
        unsigned phase = CF_PAIR_PREPARED;
        if (printf("%u\n",phase) < 0) return 1;
        for (unsigned j=0; j<4; ++j) {
            phase = cf_decision(6,1,6,1,phase,actions[i][j]);
            if (printf("%u\n",phase) < 0) return 1;
        }
    }
    const unsigned disconnected[][3] = {{1,2,1},{3,3,1},{1,2,0},{3,3,0},{2,3,1},{3,4,1}};
    for (unsigned i=0; i<6; ++i) {
        const unsigned *v = disconnected[i];
        if (printf("%u\n",retained_pair(v[0],v[1],v[2])) < 0) return 1;
    }
    const unsigned ops[] = {0,1,384,385,768,769,1152,1153};
    for (unsigned i=0; i<8; ++i)
        for (unsigned e=2; e<=5; ++e)
            if (printf("%u\n",full_ticket(384,ops[i],e)) < 0) return 1;
    for (unsigned i=0; i<8; ++i)
        for (unsigned sender=1; sender<=2; ++sender)
            if (printf("%u\n",pool_wire(384,ops[i],sender)) < 0) return 1;
    for (unsigned slots=384; slots<=1536; slots*=4) {
        unsigned serial = 0;
        for (unsigned op=1; op<=3*slots; ++op) {
            for (unsigned sender=1; sender<=(op <= slots ? 1u : 2u); ++sender) {
                const struct pool_key key = {6,11,3,7,1,op,sender,slots};
                if (pool_wire(slots,op,sender) != ++serial) return 1;
                for (unsigned pos=0; pos<2097152; pos+=16384) {
                    const struct span_header frame = pool_span(key,pos);
                    if (pool_end(key,pos,frame) != pos+16384) return 1;
                    for (unsigned j=0; j<12; ++j) {
                        struct span_header bad = frame;
                        bad.word[j] = cf_encode32(cf_decode32(frame.word[j])^1u);
                        if (pool_end(key,pos,bad)) return 1;
                    }
                }
            }
        }
        if (serial != 5*slots) return 1;
    }
    const unsigned sparse[][3] = {
        {1,17,1},{2,384,1},{3,388,1},{4,615,1},{5,769,1},{5,388,1},{5,769,0},{0,17,1}
    };
    for (unsigned i=0; i<8; ++i)
        if (printf("%u\n",sparse_step(sparse[i][0],sparse[i][1],sparse[i][2])) < 0) return 1;
    for (unsigned r=1; r<=3; ++r)
        for (unsigned i=0; i<4; ++i)
            if (printf("%u\n",locked_slot(r,i)) < 0) return 1;
    const unsigned route[] = {0,7,31,32,63,64,95,383,384};
    for (unsigned i=0; i<9; ++i)
        if (printf("%u\n%u\n",matched_fill(384,route[i]),matched_swap(384,route[i])) < 0) return 1;
    for (unsigned slots=384; slots<=1536; slots*=4) {
        unsigned char filled[1536] = {0};
        for (unsigned i=0; i<slots; ++i) {
            const unsigned fill = matched_fill(slots,i);
            if (!fill || fill > slots || filled[fill-1]) return 1;
            filled[fill-1] = 1;
            const unsigned pair = matched_swap(slots,i);
            if (pool_block(slots,fill,1) != pool_block(slots,pair,2) || pool_block(slots,pair,1) != i ||
                pool_version(slots,fill,1) != pool_version(slots,pair,2) || pool_version(slots,pair,1) != 2) return 1;
        }
    }
    const unsigned cal[][4] = {
        {8,1,2,1},{8,8,37,1},{8,9,385,1},{8,16,392,1},{96,96,93,1},
        {96,97,385,1},{96,192,480,1},{96,192,480,0},{96,192,479,1},{96,0,2,1}
    };
    for (unsigned i=0; i<10; ++i) {
        const unsigned *v = cal[i];
        if (printf("%u\n",calibration_step(384,v[0],v[1],v[2],v[3])) < 0) return 1;
    }
    for (unsigned count=8; count<=96; count*=12) {
        unsigned cursor = 1;
        for (unsigned i=0; i<2*count; ++i) {
            const unsigned op = i < count ? matched_fill(1536,i) : matched_swap(1536,i-count);
            if (calibration_step(1536,count,cursor,op,0) ||
                calibration_step(1536,count,cursor,op+1,1)) return 1;
            cursor = calibration_step(1536,count,cursor,op,1);
            if (cursor != i+2) return 1;
        }
    }
    if (manifest_offset(1536,3071,2) != 196576 || manifest_offset(1536,3072,1) != 196608)
        return 1;
    struct meter spaced = {.spaced=1};
    const unsigned schedule[][2] = {
        {0,1},{1,1},{1,0},{3,1},{4,1},{7199999,1},{7200000,1},{0,1}
    };
    for (unsigned i=0; i<8; ++i) {
        const unsigned verdict = charge(&spaced,schedule[i][0],schedule[i][1],48);
        if (printf("%u %u %u\n",verdict,spaced.state.ctrl,spaced.state.data) < 0) return 1;
    }
    const unsigned identities[][2] = {{0,1},{0,2},{383,2},{384,1},{767,2},{768,1},{0,0},{1,3}};
    for (unsigned i=0; i<8; ++i)
        if (printf("%u\n",manifest_offset(384,identities[i][0],identities[i][1])) < 0) return 1;
    return fflush(stdout) != 0;
}
