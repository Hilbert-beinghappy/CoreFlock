// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_RECEIVER_H
#define CF_RECEIVER_H
#include "reclaim_time.h"
static int stamp(uint64_t *ns)
{
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC,&t) || t.tv_sec < 0 ||
        (uint64_t)t.tv_sec >= UINT64_MAX/1000000000u) return 0;
    *ns = (uint64_t)t.tv_sec*1000000000u+(uint64_t)t.tv_nsec;
    return 1;
}

static int local_receiver(int request, int release)
{
    const size_t bytes = 3221225472ULL;
    struct reclaim_time t = {0};
    uint64_t start;
    if (locked_bytes() || !stamp(&start) ||
        write(request,&start,sizeof start) != (ssize_t)sizeof start ||
        read(release,&t,sizeof t) != (ssize_t)sizeof t || t.stop != start) return 1;
    uint8_t *p = mmap(NULL,bytes,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
    if (p == MAP_FAILED || madvise(p,bytes,MADV_DONTDUMP) || madvise(p,bytes,MADV_NOHUGEPAGE) ||
        mlock(p,bytes) || locked_bytes() != bytes) return 2;
    memset(p,0xca,bytes);
    int ok = stamp(&t.written);
    const volatile uint8_t *view = p;
    size_t count = 0;
    while (count < bytes && view[count] == 0xca) ++count;
    ok = ok && stamp(&t.checked);
    explicit_bzero(p,bytes);
    if (munlock(p,bytes) || munmap(p,bytes) || locked_bytes() || !ok) return 3;
    const unsigned status = full_reclaim(t,count);
    if (!status || dprintf(STDERR_FILENO,"local %u %zu %" PRIu64 " %" PRIu64 " %" PRIu64
        " %" PRIu64 " %" PRIu64 " %" PRIu64 "\n",status,count,t.last-start,t.erased-start,
        t.unlocked-start,t.removed-start,t.written-start,t.checked-start) < 0) return 4;
    return status == 1 ? 0 : 5;
}

#endif
