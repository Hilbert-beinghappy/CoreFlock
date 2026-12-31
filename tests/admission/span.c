// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_view_span.h"
#include <stdio.h>
#include <string.h>

enum { capacity = 3*CF_VIEW_BLOCK };
static unsigned char data[capacity], reference[capacity], scratch[CF_VIEW_BLOCK];

static int write_range(uint64_t offset, uint64_t length, unsigned char value)
{
    while (length) {
        const uint32_t count = cf_view_span(capacity,offset,length,0,1);
        if (!count || count > CF_VIEW_BLOCK) return 0;
        const uint64_t first = offset - offset % CF_VIEW_BLOCK;
        if (cf_view_span(capacity,offset,length,1,1) != CF_VIEW_BUSY ||
            cf_view_span(capacity,offset,length,0,0) != CF_VIEW_BUSY) return 0;
        memcpy(scratch,data+first,sizeof scratch);
        memset(scratch+(offset-first),value,count);
        memcpy(data+first,scratch,sizeof scratch);
        memset(scratch,0,sizeof scratch);
        offset += count;
        length -= count;
    }
    return 1;
}

int main(void)
{
    if (cf_view_span(capacity,capacity,0,1,0) != CF_VIEW_DONE ||
        cf_view_span(capacity,capacity+1,0,0,1) ||
        cf_view_span(UINT64_MAX,UINT64_MAX,1,0,1) ||
        cf_view_span(UINT64_MAX,UINT64_MAX-1,1,0,1) != 1 ||
        write_range(UINT64_MAX,1,1) || write_range(1,UINT64_MAX,2) ||
        write_range(CF_VIEW_BLOCK-1,2*CF_VIEW_BLOCK+2,3) ||
        memcmp(data,reference,capacity)) return 1;
    uint64_t seed = 17;
    for (unsigned i=1; i<=128; ++i) {
        seed = (seed*48271) % 2147483647;
        const uint64_t offset = i <= 3 ? capacity-i*CF_VIEW_BLOCK : seed % capacity;
        const uint64_t length = i <= 3 ? CF_VIEW_BLOCK : 1+seed % (capacity-offset);
        if (!write_range(offset,length,(unsigned char)i)) return 1;
        memset(reference+offset,(int)i,length);
        if (memcmp(data,reference,capacity)) return 1;
    }
    for (unsigned i=0; i<sizeof scratch; ++i) if (scratch[i]) return 1;
    puts("views 128 scratch 2097152");
    return 0;
}
