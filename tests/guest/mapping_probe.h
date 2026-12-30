// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TEST_MAPPING_PROBE_H
#define CF_TEST_MAPPING_PROBE_H
#include "cf_mapping.h"
#include <inttypes.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static uint64_t locked_bytes(void)
{
    FILE *const fp = fopen("/proc/self/status", "r");
    if (!fp) return UINT64_MAX;
    char line[512];
    uint64_t kib, result = UINT64_MAX;
    unsigned found = 0;
    while (fgets(line, sizeof line, fp)) {
        if (sscanf(line, "VmLck: %" SCNu64 " kB", &kib) == 1 && kib <= UINT64_MAX / 1024u) {
            ++found;
            result = kib * 1024u;
        }
    }
    const int error = ferror(fp);
    if (fclose(fp) || error || found != 1) return UINT64_MAX;
    return result;
}

/* Read only the kernel-generated fields from this process. Do not log addresses. */
static int inspect_mapping(struct cf_mapping *m, int removed, uint64_t observed)
{
    FILE *const fp = fopen("/proc/self/smaps", "r");
    if (!fp) return 1;
    char line[8192];
    const uint64_t end = m->base + m->need;
    uint64_t seen = 0;
    unsigned found = 0;
    int overlap = 0, bad = 0;
    uint64_t clean = 0, dirty = 0, huge = 0;
    const char *const keys[] = {"Size:", "KernelPageSize:", "Rss:", "Anonymous:",
                               "Locked:", "Swap:", "Shared_Clean:", "Shared_Dirty:",
                               "KSM:", "AnonHugePages:"};
    uint64_t *const dest[] = {&m->size, &m->page, &m->rss, &m->anon, &m->locked,
                              &m->swap, &clean, &dirty, &m->ksm, &huge};
    while (fgets(line, sizeof line, fp)) {
        uint64_t lo, hi, inode, off;
        unsigned major, minor;
        char perm[5], extra;
        if (!strchr(line, '\n')) { bad = 1; break; }
        const int cols = sscanf(line, "%" SCNx64 "-%" SCNx64 " %4s %" SCNx64
                                " %x:%x %" SCNu64 " %c",
                                &lo, &hi, perm, &off, &major, &minor, &inode, &extra);
        if (cols >= 2) {
            if (cols < 7 || hi <= lo) { bad = 1; break; }
            overlap = lo < end && m->base < hi;
            if (!overlap || removed) {
                if (overlap) ++found;
                continue;
            }
            ++found;
            if (found != 1) continue;
            m->lo = lo;
            m->hi = hi;
            if (cols != 7 || off || inode || major || minor) m->file = hi-lo;
            if (!m->file && !strcmp(perm, "rw-p")) m->flags |= 4;
            continue;
        }
        if (!overlap || removed || found != 1) continue;
        if (!strncmp(line, "VmFlags:", 8)) {
            if (seen & 1024u) { bad = 1; break; }
            seen |= 1024u;
            if (strstr(line, " dd ")) m->flags |= 8;
            if (!strstr(line, " mg ")) m->flags |= 16;
            if (!strstr(line, " lo ") || !strstr(line, " nh ")) bad = 1;
            continue;
        }
        char key[64], unit[8];
        uint64_t kib;
        if (sscanf(line, "%63s %" SCNu64 " %7s", key, &kib, unit) != 3) continue;
        for (unsigned i = 0; i < 10; ++i) {
            if (strcmp(key, keys[i])) continue;
            if (strcmp(unit, "kB") || kib > UINT64_MAX/1024u || (seen & (1u << i))) {
                bad = 1;
                break;
            }
            seen |= 1u << i;
            *dest[i] = kib * 1024u;
        }
    }
    if (ferror(fp)) bad = 1;
    if (fclose(fp)) bad = 1;
    if (removed) return bad || found;
    if (bad || !found || seen != 2047 || huge || dirty > UINT64_MAX-clean) return 1;
    m->count = found;
    m->shared = clean + dirty;
    m->owner = (uint64_t)getpid();
    m->observed = observed;
    m->flags |= 32;
    return 0;
}

#endif
