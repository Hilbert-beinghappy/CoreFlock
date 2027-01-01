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
#endif
