// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_PREVIEW_H
#define CF_PREVIEW_H
#include "cf_admission.h"
#include <stddef.h>

enum { FRAME_MAX = 128 };
enum result { FORMAT, ELIGIBLE, CAPACITY, POLICY };

static inline int span(size_t n, size_t pos, size_t count)
{
    return n <= FRAME_MAX && pos <= n && count <= n - pos;
}

static inline enum result verdict(struct cf_admission v, size_t n,
                                  uint64_t request, uint64_t bytes)
{
    if (n > FRAME_MAX || !request || !bytes) return FORMAT;
    v.bytes = bytes;
    if (cf_admit(v)) return ELIGIBLE;
    /* Classify a refusal on a private copy. Never reserve or execute it. */
    v.used = 0;
    v.ceiling = v.bytes = 1;
    return cf_admit(v) ? CAPACITY : POLICY;
}
#endif
