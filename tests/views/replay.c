// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_bytes.h"
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX && sizeof(struct cf_payload) == 4,
               "four byte payload");
struct block { unsigned slot, gen, ver, a, b; };
struct window { unsigned mode, id, off, len, done; };
struct state {
    unsigned last, live, spare[2];
    struct block block[4];
    struct cf_payload payload[6];
    struct window w;
};
struct result { unsigned k, done, read; };

static unsigned width(unsigned off, unsigned len)
{
    const unsigned room = 4u - off%4u;
    return len < room ? len : room;
}

static unsigned word(struct cf_payload p)
{
    return p.b0 | ((unsigned)p.b1 << 8) | ((unsigned)p.b2 << 16) | ((unsigned)p.b3 << 24);
}

static void reset_pool(struct state *s, unsigned id, unsigned gen)
{
    *s = (struct state){.last=id, .live=gen != 0, .spare={2,5}};
    for (unsigned j = 0; j < 4; ++j) {
        s->block[j].slot = j + j/2;
        s->block[j].gen = gen;
    }
}

static unsigned access_byte(struct cf_payload *p, unsigned gen, unsigned op,
                            unsigned index, unsigned value)
{
    const struct cf_slot slot = {op == CF_WIPE ? CF_DRAIN : CF_BUSY, gen, 1, 4};
    unsigned out = 0;
    if (!cf_access(slot, p, op, gen, 1, index, value, &out)) abort();
    return out;
}

static int writing(const struct state *s, unsigned j)
{
    return s->w.mode == 1 && s->w.off/4 == j;
}

static int held(struct block b) { return b.a || b.b; }

static unsigned apply(struct state *s, const unsigned row[8], struct result *r)
{
    const unsigned op=row[0], id=row[1], off=row[2], len=row[3], data=row[7];
    const struct window w = s->w;
    *r = (struct result){.done=id == w.id ? w.done : 0};
    if (op == 6 || op == 7) {
        if (off || len || row[4] || row[5] || row[6] || data) return 7;
        if (id <= s->last || s->live != (unsigned)(op == 6)) return 2;
        if (w.mode) return 4;
        for (unsigned j=0; j<4; ++j) if (held(s->block[j])) return 4;
        reset_pool(s, id, op == 6 ? 0 : id);
        return 0;
    }
    if (!s->live) return 8;
    if (off > 16 || len > 16u-off) return 1;
    if (!len) {
        if ((op != 0 && op != 2) || id || row[4] || row[5] || row[6] || data) return 7;
        return 0;
    }
    const unsigned j = off/4, side = j/2, k = width(off,len), spare = s->spare[side];
    struct block *b = &s->block[j];
    if (row[4] != b->slot || row[5] != b->gen || row[6] != b->ver) return 2;
    struct cf_payload *p = &s->payload[b->slot], *q = &s->payload[spare];
    const int match = w.id == id && w.off == off && w.len == len;
    switch (op) {
    case 0:
        if (data) return 7;
        if (id <= s->last) return 2;
        if (!b->ver) return 3;
        if (writing(s,j) || (b->a && b->b)) return 4;
        if (!b->a) b->a = id; else b->b = id;
        s->last = id;
        r->k = k;
        for (unsigned i=0; i<k; ++i)
            r->read |= access_byte(p,b->gen,CF_READ,off%4+i,0) << (8u*i);
        return 0;
    case 1:
        if (off%4 || len != 4 || data) return 7;
        if (!id) return 2;
        if (id == b->a) b->a = 0;
        else if (id == b->b) b->b = 0;
        else return 2;
        return 0;
    case 2:
        if (w.mode == 1) return 4;
        if (w.mode == 2 ? !match : id <= s->last) return 2;
        if (held(*b)) return 4;
        if (!b->ver && k != 4) return 3;
        if ((k < 4 && data >> (8u*k)) || b->ver == UINT_MAX) return 7;
        *q = *p;
        for (unsigned i=0; i<k; ++i)
            access_byte(q,id,CF_WRITE,off%4+i,(data >> (8u*i)) & 255u);
        if (id > s->last) s->last = id;
        s->w = (struct window){1,id,off,len,w.done};
        r->k = k;
        return 0;
    case 3:
        if (w.mode != 1 || !match) return 2;
        if (word(*q) != data) return 6;
        r->done = w.done+k;
        r->k = k;
        access_byte(p,b->gen,CF_WIPE,0,0);
        s->spare[side] = b->slot;
        *b = (struct block){spare,id,b->ver+1u,0,0};
        s->w = k < len ? (struct window){2,id,off+k,len-k,r->done} : (struct window){0};
        return 0;
    case 4:
        if (data) return 7;
        if (!w.mode || !match) return 2;
        if (w.mode == 1) access_byte(q,id,CF_WIPE,0,0);
        s->w = (struct window){0};
        return 0;
    case 5:
        if (j < 2 || id || data) return 7;
        if (!b->ver) return 3;
        for (unsigned i=0; i<2; ++i)
            if (!held(s->block[i]) && !writing(s,i)) return 5;
        return 4;
    default: return 7;
    }
}

#ifndef VIEWS_CHECK
static int read_row(unsigned row[8])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 8; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 7) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    if (ferror(stdin) || (c != '\n' && c != EOF)) return -1;
    return 1;
}

static void report(const struct state *s, unsigned status, struct result r)
{
    const struct window w = s->w;
    unsigned candidate = 0, mask = 0;
    printf("%u %u %u %u %u %u",status,r.k,r.done,r.read,s->last,s->live);
    for (unsigned i=0; i<2; ++i) {
        const unsigned slot = s->spare[i];
        mask |= 1u << slot;
        const int taken = w.mode == 1 && w.off/8 == i;
        if (taken) candidate = word(s->payload[slot]);
        else if (word(s->payload[slot])) abort();
        printf(" %u %u %u %u",slot,!s->live ? 12u : taken ? 0u : 4u,taken ? 4u : 0u,s->live ? 8u : 0u);
    }
    for (unsigned j=0; j<4; ++j) {
        const struct block b = s->block[j];
        mask |= 1u << b.slot;
        if (held(b) && writing(s,j)) abort();
        printf(" %u %u %u %u %u %u",b.slot,b.gen,b.ver,b.a,b.b,word(s->payload[b.slot]));
    }
    if (mask != 63u) abort();
    printf(" %u %u %u %u %u %u\n",w.mode,w.id,w.off,w.len,w.done,candidate);
}

int main(void)
{
    struct state s;
    reset_pool(&s,0,1);
    for (unsigned n=1; ; ++n) {
        unsigned row[8];
        const int rc = read_row(row);
        if (!rc) break;
        if (rc < 0) {
            fprintf(stderr,"invalid input at row %u\n",n);
            return 2;
        }
        const struct state old = s;
        struct result r;
        const unsigned status = apply(&s,row,&r);
        if (status && (memcmp(&old,&s,sizeof s) || r.k || r.read)) return 1;
        report(&s,status,r);
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
#endif
