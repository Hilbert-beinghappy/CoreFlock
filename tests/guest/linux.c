// SPDX-License-Identifier: AGPL-3.0-only
#define _GNU_SOURCE
#include "episode.h"
#include "cf_mapping.h"
#include "cf_touch.h"
#include "cf_trial.h"
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <unistd.h>

enum scenario { FIRST, SHORT, CANCEL, LOCK_ERROR, FILE_EVIDENCE, SPLIT,
                ABSENT, HELPER_OVER, SWAP_ON, SECOND, FULL, AGAIN };

static struct {
    uint8_t *p;
    uint32_t pages, verdict;
    size_t len, locklen;
    enum scenario test;
    struct cf_mapping m;
    unsigned measured;
} run;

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
static int inspect(struct cf_mapping *m, int removed)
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
    m->observed = (uint64_t)run.test + 1u;
    m->flags |= 32;
    return 0;
}

static int round_trip(volatile uint8_t *p, size_t size)
{
    if (size != 16777216) return 0;
    for (uint32_t i=0; i<size; ++i) p[i] = marker(i);
    for (uint32_t i=0; i<size; ++i) {
        const uint8_t b = p[i];
        if (b != marker(i)) return 0;
        p[i] = invert(b);
    }
    for (uint32_t i=0; i<size; ++i)
        if (p[i] != invert(marker(i))) return 0;
    return 1;
}

uint32_t perform(uint32_t a)
{
    struct cf_mapping *const m = &run.m;
    switch (a) {
    case CF_MAP:
        run.p = mmap(NULL, run.len, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
        if (run.p == MAP_FAILED) return 1;
        m->base = (uintptr_t)run.p;
        return 0;
    case CF_PROTECT:
        return m->base == 0 || m->base % 4096u || m->base > UINT64_MAX-run.len ||
            madvise(run.p,run.len,MADV_DONTDUMP) || madvise(run.p,run.len,MADV_NOHUGEPAGE);
    case CF_TOUCH:
        if (cf_touch(run.p, run.pages, m->mode ? 90u : 165u) != run.pages) return 1;
        m->flags |= 1;
        return 0;
    case CF_LOCK:
        if (run.test == LOCK_ERROR || mlock(run.p,run.locklen)) return 1;
        m->flags |= 2;
        return 0;
    case CF_SAMPLE: {
        if (run.test == SPLIT && mprotect(run.p+4096,4096,PROT_READ)) return 1;
        if (locked_bytes() != run.locklen || inspect(m,0)) return 1;
        if (run.test == SHORT && (m->locked != run.locklen || m->count != 2)) return 1;
        if (run.test == SPLIT && m->count != 3) return 1;
        if (run.test == FILE_EVIDENCE || run.test == ABSENT) {
            if (cf_check_mapping(m) != 1) return 1;
            if (run.test == FILE_EVIDENCE) m->file = 4096;
            else m->count = 0;
        }
        if (run.test == SECOND && !round_trip(run.p,run.len)) return 1;
        run.verdict = cf_check_mapping(m);
        run.measured = 1;
        return run.verdict != m->mode+1u;
    }
    case CF_UNLOCK:
        return munlock(run.p,run.locklen) != 0;
    case CF_UNMAP:
        if (munmap(run.p,run.len)) return 1;
        return inspect(m,1) || locked_bytes() != 0;
    default: return 1;
    }
}

static int once(enum scenario test, size_t need)
{
    memset(&run,0,sizeof run);
    if (test < FULL && !single_fits(805306368,16777216,need)) {
        if (locked_bytes() != 0) return 10;
        return printf("%zu 0 8 0 0\n",need) < 0 ? 12 : 0;
    }
    run.test = test;
    run.pages = test >= FULL ? 200704u : 4096u;
    run.len = (size_t)run.pages * 4096u;
    if (run.len != need) return 13;
    run.locklen = run.len - (test == SHORT ? 4096u : 0u);
    struct cf_mapping *const m = &run.m;
    m->need = run.len;
    m->pid = (uint64_t)getpid();
    m->epoch = (unsigned)test + 1u;
    m->mode = test >= FULL ? 1u : 0u;
    if (locked_bytes() != 0) return 10;
    struct record r = {0};
    const unsigned helper = test == HELPER_OVER ? 50331649u : 50331648u;
    const unsigned swap = test == SWAP_ON ? 1u : 0u;
    if (helper > 50331648u || swap != 0) r.first = 8;
    else r = episode(test == CANCEL ? CF_LOCK : CF_END);
    fprintf(stderr,"case=%u order=%u failures=%u sampled=%u maps=%" PRIu64
            " size=%" PRIu64 " rss=%" PRIu64 " anonymous=%" PRIu64 " locked=%" PRIu64
            " swap=%" PRIu64 " flags=%" PRIu64 "\n", (unsigned)test,r.order,r.errors,
            run.measured,m->count,m->size,m->rss,m->anon,m->locked,m->swap,m->flags);
    if ((r.errors & 193u) || (r.first == 5 && !run.measured) || locked_bytes() != 0) return 11;
    if (printf("%zu %u %u %u %u\n",run.len,r.order,r.first,r.cancel,run.verdict) < 0) return 12;
    return 0;
}

int main(int argc, char **argv)
{
    struct rlimit lim;
    if (argc != 2 || sysconf(_SC_PAGESIZE) != 4096 || getrlimit(RLIMIT_MEMLOCK,&lim) ||
        lim.rlim_cur != 822083584 || lim.rlim_max != 822083584) return 20;
    if (!strcmp(argv[1],"small")) {
        for (unsigned i = FIRST; i <= SECOND; ++i) {
            const int rc = once((enum scenario)i,16777216);
            if (rc) return rc;
        }
        if (once(SECOND,805306369) || once(SECOND,1610612736)) return 23;
    } else if (!strcmp(argv[1],"full")) {
        if (once(FULL,822083584) || once(AGAIN,822083584)) return 21;
    } else return 22;
    return ferror(stdout) || fflush(stdout) != 0 || ferror(stderr);
}
