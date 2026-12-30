// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_progress.h"

/*@ assigns \nothing;
    behavior reject:
      assumes !((n == 384 || n == 1536) && a != 0 && c > 0 && c <= 4*n && e.attempt == a && e.seq == c && e.verified == 1 && e.final_version == 2);
      ensures \result == 0;
    behavior firstLocal:
      assumes (n == 384 || n == 1536) && a != 0 && c > 0 && c <= 4*n && e.attempt == a && e.seq == c && e.verified == 1 && e.final_version == 2 && c <= n;
      ensures \result == ((e.id == c-1 && e.input == 1 && e.evict == 4294967295 && e.outbound == 0) ? c+1 : 0);
    behavior firstRemote:
      assumes (n == 384 || n == 1536) && a != 0 && c > 0 && c <= 4*n && e.attempt == a && e.seq == c && e.verified == 1 && e.final_version == 2 && n < c && c <= 2*n;
      ensures \result == ((e.id == n + (5*(c-n-1) + 1)%n && e.input == 1 && e.evict == c-n-1 && e.outbound == 2) ? c+1 : 0);
    behavior secondLocal:
      assumes (n == 384 || n == 1536) && a != 0 && c > 0 && c <= 4*n && e.attempt == a && e.seq == c && e.verified == 1 && e.final_version == 2 && 2*n < c && c <= 3*n;
      ensures \result == ((e.id == 4*n-c && e.input == 2 && e.evict == 4294967295 && e.outbound == 0) ? c+1 : 0);
    behavior secondRemote:
      assumes (n == 384 || n == 1536) && a != 0 && c > 0 && c <= 4*n && e.attempt == a && e.seq == c && e.verified == 1 && e.final_version == 2 && 3*n < c;
      ensures \result == ((e.id == (7*(c-3*n-1) + 3)%n && e.input == 2 && e.evict == 5*n-c && e.outbound == 2) ? c+1 : 0);
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_progress(uint32_t n, uint32_t a, uint32_t c, struct cf_progress_record e)
{
    if ((n != 384 && n != 1536) || !a || !c || c > 4*n ||
        e.attempt != a || e.seq != c || e.verified != 1 || e.final_version != 2)
        return 0;
    /* Check independently of the worker that generated the schedule. */
    if (c <= n)
        return e.id == c-1 && e.input == 1 && e.evict == UINT32_MAX &&
               !e.outbound ? c+1 : 0;
    if (c <= 2*n)
        return e.id == n + (5*(c-n-1)+1)%n && e.input == 1 &&
               e.evict == c-n-1 && e.outbound == 2 ? c+1 : 0;
    if (c <= 3*n)
        return e.id == 4*n-c && e.input == 2 && e.evict == UINT32_MAX &&
               !e.outbound ? c+1 : 0;
    return e.id == (7*(c-3*n-1)+3)%n && e.input == 2 &&
           e.evict == 5*n-c && e.outbound == 2 ? c+1 : 0;
}
