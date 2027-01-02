// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_PAGE_FIXTURE_H
#define CF_PAGE_FIXTURE_H
#include <stdint.h>

static inline unsigned mate_page(unsigned i)
{
    return i < 512 ? i+512 : i-512;
}

static inline unsigned compact_page(unsigned p)
{
    if (p < 512) return p;
    return p >= 786432 && p < 786944 ? p-786432+512 : 1024;
}

static inline unsigned first_page(unsigned i, unsigned width)
{
    if (i >= 1024 || (width != 1 && width != 16 && width != 64 && width != 512)) return 1024;
    return i-i%width;
}

static inline unsigned page_ticket(unsigned trace, unsigned n, unsigned part)
{
    return trace < 8 && n < 1280 && part < 2 ? 1+trace*2560+n*2+part : 0;
}

static inline unsigned page_span(unsigned pos, unsigned left)
{
    const unsigned room = 4096-pos%4096;
    return left < room ? left : room;
}

struct page_request { unsigned address, bytes, write; };

static inline struct page_request page_trace(unsigned t, unsigned n)
{
    if (t >= 8 || n >= 1280) return (struct page_request){0,0,0};
    const unsigned seed = (2*n*n+65537*n+2139119)%4194304;
    const unsigned cluster = n%10 == 9 ? 419430+seed%3774874 : seed%419430;
    unsigned pos = seed;
    if (!t) pos = n%1024*4096;
    else if (t == 1) pos = (1023-n%1024)*4096;
    else if (t == 3) pos = cluster;
    else if (t == 4) pos = seed%1023*4096+4095;
    else if (t == 6) pos = (cluster+(n < 640 ? 0u : 2097152u))%4194304;
    return (struct page_request){pos,t < 2 ? 4096u : t == 4 ? 2u : 1u,
        t == 4 || (t == 5 && n%10 < 3) || t == 7};
}
#endif
