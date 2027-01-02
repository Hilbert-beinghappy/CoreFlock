// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_grain.h"
#include "cf_page_pair.h"
#include "page_fixture.h"
#include <stdio.h>
#include <string.h>

enum { PAGE = 4096, COUNT = 1024 };
static unsigned char store[COUNT][PAGE], oracle[COUNT][PAGE], scratch[PAGE];
static struct cf_page map[COUNT];
static uint32_t versions[COUNT];

static int check_page(unsigned i)
{
    const unsigned pos = compact_page(map[i].position);
    return pos < COUNT && map[i].version == versions[i] &&
           !memcmp(store[pos],oracle[i],PAGE);
}

static int exchange_page(unsigned i, unsigned ticket, unsigned cancel)
{
    const unsigned j = mate_page(i);
    if (!check_page(i) || !check_page(j)) return 0;
    const unsigned x = compact_page(map[i].position), y = compact_page(map[j].position);
    struct cf_page_pair before = {map[i],map[j]};
    before.a.pending = before.b.pending = ticket;
    memcpy(scratch,store[x],PAGE);
    const struct cf_page_pair out = cf_page_exchange(before,ticket,1,cancel);
    if (cancel) return !memcmp(&out,&before,sizeof out) && check_page(i) && check_page(j);
    if (out.a.position != before.b.position || out.b.position != before.a.position) return 0;
    memcpy(store[x],store[y],PAGE);
    memcpy(store[y],scratch,PAGE);
    map[i] = out.a;
    map[j] = out.b;
    return check_page(i) && check_page(j);
}

static void edit(unsigned i, unsigned offset, unsigned char value)
{
    store[compact_page(map[i].position)][offset] = value;
    map[i].flags = 3;
    ++map[i].version;
    oracle[i][offset] = value;
    ++versions[i];
}

static void initialize(unsigned dirty)
{
    for (unsigned i=0; i<COUNT; ++i) {
        map[i] = (struct cf_page){i < 512 ? i : i-512+786432,1,1,0,dirty ? 3u : 1u,1,0,0};
        versions[i] = 1;
        for (unsigned j=0; j<PAGE; ++j)
            store[i][j] = oracle[i][j] = (unsigned char)((i*29+j*17+i/256)%251);
    }
}

static int replay(unsigned fixed)
{
    initialize(0);
    unsigned level = fixed ? fixed : 2, hot = 0, ticket = 0, moved = 0;
    for (unsigned window=0; window<3; ++window) {
        const unsigned width = cf_grain_bytes(level)/PAGE;
        unsigned char imported[COUNT] = {0};
        unsigned trips = 0, fetched = 0, useful = 0;
        for (unsigned n=0; n<256; ++n) {
            const unsigned i = window == 0 ? 512+n : window == 1 ? 1023-n : (n*197+19)%1024;
            const unsigned start = first_page(i,width);
            if (start >= COUNT || !check_page(i)) return 0;
            if (map[i].position >= 786432) {
                ++trips;
                for (unsigned k=start; k<start+width; ++k) {
                    if (map[k].position < 786432) continue;
                    if (!exchange_page(k,++ticket,0)) return 0;
                    imported[k] = 1;
                    imported[mate_page(k)] = 0;
                    ++moved;
                    fetched += PAGE;
                }
            }
            if (map[i].position >= 786432 || !check_page(i)) return 0;
            if (imported[i]) {
                useful += window == 2 ? 1u : PAGE;
                imported[i] = 0;
            }
            if (n%10 < 3 && i+1 < COUNT) {
                if (!check_page(i+1)) return 0;
                edit(i,PAGE-1,(unsigned char)n);
                edit(i+1,0,(unsigned char)(255-n));
            }
            if (!check_page(i) || (i && !check_page(i-1)) || (i+1 < COUNT && !check_page(i+1))) return 0;
        }
        if (!exchange_page(511,++ticket,1)) return 0;
        edit(512,0,(unsigned char)(window+1));
        for (unsigned i=0; i<COUNT; ++i) if (!check_page(i)) return 0;
        if (!fixed) {
            if (useful > fetched) return 0;
            struct cf_grain_window w = {256,useful,fetched,fetched-useful,524288,trips,
                window < 2 ? trips/2 : 0,0,0,0,0};
            const struct cf_grain_choice next = cf_grain_step(level,hot,w);
            const unsigned expected[] = {2,3,2};
            if (next.level != expected[window] || next.blocked) return 0;
            level = next.level;
            hot = next.hot;
        }
    }
    return moved && printf("fixture %u %u %u %u\n",fixed,level,moved,ticket) > 0;
}

/* Instrumentation belongs to the reference fixture, outside the worker directory. */
static unsigned char used[COUNT][PAGE/8], imported[COUNT];

static int play_trace(unsigned fixed, unsigned t)
{
    initialize(t == 7);
    unsigned level = fixed ? fixed : 2, hot = 0, ticket = 0;
    for (unsigned window=0; window<5; ++window) {
        const unsigned width = cf_grain_bytes(level)/PAGE;
        struct cf_grain_window w = {.budget=524288};
        unsigned reads = 0, writes = 0;
        memset(imported,0,sizeof imported);
        for (unsigned n=window*256; n<(window+1)*256; ++n) {
            const struct page_request r = page_trace(t,n);
            if (!r.bytes || r.address > sizeof store-r.bytes) return 0;
            unsigned pos = r.address, left = r.bytes;
            while (left) {
                const unsigned i = pos/PAGE, off = pos%PAGE, len = page_span(pos,left);
                const unsigned start = first_page(i,width);
                if (!len || start >= COUNT || !check_page(i)) return 0;
                if (map[i].position >= 786432) {
                    ++w.trips;
                    for (unsigned k=start; k<start+width; ++k) {
                        if (map[k].position < 786432) continue;
                        if (!exchange_page(k,++ticket,0)) return 0;
                        imported[k] = 1;
                        imported[mate_page(k)] = 0;
                        memset(used[k],0,sizeof used[k]);
                        w.fetched += PAGE;
                    }
                }
                if (map[i].position >= 786432 || !check_page(i)) return 0;
                if (imported[i]) {
                    for (unsigned j=off; j<off+len; ++j) {
                        const unsigned char mask = (unsigned char)(1u << (j%8));
                        if (!(used[i][j/8] & mask)) ++w.useful;
                        used[i][j/8] |= mask;
                    }
                }
                if (r.write) {
                    if (len != 1) return 0;
                    edit(i,off,(unsigned char)(n+pos));
                    writes += len;
                } else {
                    if (memcmp(store[compact_page(map[i].position)]+off,oracle[i]+off,len)) return 0;
                    reads += len;
                }
                if (!check_page(i) || (i && !check_page(i-1)) ||
                    (i+1 < COUNT && !check_page(i+1))) return 0;
                left -= len;
                pos += len;
            }
            ++w.completed;
        }
        if (!exchange_page(511,++ticket,1) || w.useful > w.fetched) return 0;
        for (unsigned i=0; i<COUNT; ++i) if (!check_page(i)) return 0;
        w.extra = w.fetched-w.useful;
        /* Sequential groups can combine adjacent trips at the next level. */
        w.saved = t < 2 && level < 4 ? w.trips/2 : 0;
        const unsigned previous = level;
        if (!fixed && w.fetched) {
            const struct cf_grain_choice next = cf_grain_step(level,hot,w);
            if (!next.level || next.blocked) return 0;
            level = next.level;
            hot = next.hot;
        } else hot = 0;
        if (printf("range %u %u %u %u %u %u %u %u %u %u %u\n",
            fixed,t,window,previous,level,reads,writes,w.fetched,w.useful,w.trips,w.saved) < 0)
            return 0;
    }
    return 1;
}

static int emit_requests(void)
{
    for (unsigned t=0; t<8; ++t) {
        unsigned writes = 0, hits = 0;
        for (unsigned n=0; n<1280; ++n) {
            const struct page_request r = page_trace(t,n);
            if (!r.bytes || r.address > sizeof store-r.bytes ||
                printf("%u %u %u %u %u\n",t,n,r.address,r.bytes,r.write) < 0) return 1;
            writes += r.write;
            if (r.address < 419430) ++hits;
        }
        if ((t == 5 && writes != 384) || (t == 3 && hits != 1152)) return 1;
    }
    return fflush(stdout) != 0;
}

int main(int argc, char **argv)
{
    if (argc == 2 && !strcmp(argv[1],"requests")) return emit_requests();
    if (argc == 2 && !strcmp(argv[1],"ranges")) {
        for (unsigned i=1; i<=5; ++i)
            for (unsigned t=0; t<8; ++t) if (!play_trace(i%5,t)) return 1;
        return fflush(stdout) != 0;
    }
    if (argc != 1) return 1;
    for (unsigned i=1; i<=5; ++i) if (!replay(i%5)) return 1;
    return 0;
}
