// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_VIEW_SPAN_H
#define CF_VIEW_SPAN_H
#include <stdint.h>

enum { CF_VIEW_INVALID = 0, CF_VIEW_BLOCK = 2097152,
       CF_VIEW_BUSY = CF_VIEW_BLOCK+1, CF_VIEW_DONE = CF_VIEW_BLOCK+2 };

/* A positive count up to CF_VIEW_BLOCK describes one segment. Advance only
   after commit. The caller serializes a single outstanding view per cursor. */
static inline uint32_t cf_view_span(uint64_t size, uint64_t offset, uint64_t length,
                                    uint32_t active, uint32_t available)
{
    if (offset > size || length > size-offset) return CF_VIEW_INVALID;
    if (!length) return CF_VIEW_DONE;
    if (active || !available) return CF_VIEW_BUSY;
    const uint32_t room = CF_VIEW_BLOCK - (uint32_t)(offset % CF_VIEW_BLOCK);
    return length < room ? (uint32_t)length : room;
}
#endif
