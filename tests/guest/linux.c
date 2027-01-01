// SPDX-License-Identifier: AGPL-3.0-only
#define _GNU_SOURCE
#include "episode.h"
#include "cf_mapping.h"
#include "cf_visit.h"
#include "cf_progress.h"
#include "cf_touch.h"
#include "cf_trial.h"
#include <dlfcn.h>
#include <sys/random.h>
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <unistd.h>
#include <sys/wait.h>
#include <time.h>
#include <signal.h>

enum scenario { FIRST, SHORT, CANCEL, LOCK_ERROR, FILE_EVIDENCE, SPLIT,
                ABSENT, HELPER_OVER, SWAP_ON, SECOND, FULL, AGAIN };

static struct {
    uint8_t *p;
    uint32_t pages, verdict;
    size_t len, locklen;
    enum scenario test;
    struct cf_mapping m;
    unsigned measured;
    size_t checked;
} run;

static uint64_t prior_completion;

#include "mapping_probe.h"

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

typedef unsigned char *(*sha256_fn)(const unsigned char *, size_t, unsigned char *);
struct versions { uint8_t original[32], updated[32]; };
_Static_assert(sizeof(struct versions) * LOCAL_BLOCKS == 512, "digest table");

static int prepare_block(uint8_t *p, struct versions *v, sha256_fn digest)
{
    uint32_t done = 0;
    while (done < BLOCK_BYTES) {
        const ssize_t got = getrandom(p+done,BLOCK_BYTES-done,0);
        if (got <= 0 || got > BLOCK_BYTES) return 0;
        done = fill_cursor(done,(uint32_t)got);
        if (!done) return 0;
    }
    if (!digest(p,BLOCK_BYTES,v->original)) return 0;
    for (uint32_t j=0; j<BLOCK_BYTES; ++j) p[j] ^= 255u;
    if (!digest(p,BLOCK_BYTES,v->updated)) return 0;
    for (uint32_t j=0; j<BLOCK_BYTES; ++j) p[j] ^= 255u;
    return memcmp(v->original,v->updated,32) != 0;
}

_Static_assert(sizeof(struct versions)*2*STABLE_BLOCKS == 49152, "full manifest");

static int stage_manifest(uint8_t *stage, struct versions *table, sha256_fn digest)
{
    uint32_t cursor = STABLE_BLOCKS;
    for (uint32_t i=STABLE_BLOCKS; i<2*STABLE_BLOCKS; ++i) {
        uint8_t actual[32];
        int ok = prepare_block(stage,&table[i],digest) && digest(stage,BLOCK_BYTES,actual) &&
                 !memcmp(actual,table[i].original,32);
        if (ok) {
            for (uint32_t j=0; j<BLOCK_BYTES; ++j) stage[j] = invert(stage[j]);
            ok = digest(stage,BLOCK_BYTES,actual) && !memcmp(actual,table[i].updated,32);
        }
        explicit_bzero(actual,sizeof actual);
        explicit_bzero(stage,BLOCK_BYTES);
        unsigned cleared = 1;
        for (uint32_t j=0; j<BLOCK_BYTES; ++j)
            if (((volatile uint8_t *)stage)[j]) cleared = 0;
        cursor = stream_complete(cursor,i,(unsigned)ok,cleared);
        if (!cursor) return 0;
    }
    return cursor == 2*STABLE_BLOCKS &&
           fprintf(stderr,"manifest entries=%u bytes=%zu cleared=%u\n",cursor,
                   cursor*sizeof *table,BLOCK_BYTES) > 0;
}

static int read_blocks(uint8_t *p, struct versions *v, sha256_fn digest, unsigned count)
{
    uint8_t actual[32];
    for (unsigned i=0; i<count; ++i)
        if (!prepare_block(p+i*BLOCK_BYTES,&v[i],digest)) return 0;
    if (run.test == AGAIN && (count != STABLE_BLOCKS ||
        !stage_manifest(p+STABLE_BLOCKS*BLOCK_BYTES,v,digest))) return 0;
    p[BLOCK_BYTES-1] ^= 1u;
    if (!digest(p,BLOCK_BYTES,actual) || read_step(count,1,memcmp(actual,v[0].original,32) == 0)) return 0;
    p[BLOCK_BYTES-1] ^= 1u;
    uint32_t phase = 1;
    for (unsigned pass=0; pass<2; ++pass) {
        for (unsigned i=0; i<count; ++i) {
            uint8_t *const block = p+i*BLOCK_BYTES;
            const uint8_t *expected = pass ? v[i].updated : v[i].original;
            if (!digest(block,BLOCK_BYTES,actual)) return 0;
            phase = read_step(count,phase,memcmp(actual,expected,32) == 0);
            if (!phase) return 0;
            if (!pass) {
                for (uint32_t j=0; j<BLOCK_BYTES; ++j) block[j] = invert(block[j]);
            } else if (read_step(count,phase-1,memcmp(actual,v[i].original,32) == 0)) return 0;
        }
    }
    explicit_bzero(actual,sizeof actual);
    return phase == 2*count+1;
}

static int volatile_trial(uint8_t *p, size_t len, struct versions *table, unsigned count)
{
    if (!((count == LOCAL_BLOCKS && len == 16777216) ||
          (count == STABLE_BLOCKS && len == 822083584))) return 0;
    void *lib = dlopen("libcrypto.so.3",RTLD_NOW|RTLD_LOCAL);
    void *symbol = lib ? dlsym(lib,"SHA256") : NULL;
    sha256_fn digest = NULL;
    _Static_assert(sizeof digest == sizeof symbol, "Linux function pointer ABI");
    memcpy(&digest,&symbol,sizeof digest);
    int ok = digest && read_blocks(p,table,digest,count);
    const unsigned entries = run.test == AGAIN ? 2*count : count;
    for (size_t j=(size_t)count*BLOCK_BYTES; j<len; ++j) {
        const int staged = run.test == AGAIN && j < (size_t)(count+1)*BLOCK_BYTES;
        if (p[j] != (staged || j%4096 ? 0u : 90u)) ok = 0;
    }
    explicit_bzero(table,entries*sizeof *table);
    explicit_bzero(p,len);
    for (size_t j=0; j<len; ++j) if (((volatile uint8_t *)p)[j]) ok = 0;
    if (lib && dlclose(lib)) ok = 0;
    return ok && fprintf(stderr,"entropy blocks=%u phases=%u table=%zu wiped=%zu\n",
                         count,2*count,entries*sizeof *table,len) > 0;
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
        if (run.test == AGAIN) {
            const volatile uint8_t *bytes = run.p;
            for (; run.checked < run.len; ++run.checked)
                if (bytes[run.checked]) return 1;
        }
        if (cf_touch(run.p, run.pages, m->mode ? 90u : 165u) != run.pages) return 1;
        m->flags |= 1;
        return 0;
    case CF_LOCK:
        if (run.test == LOCK_ERROR || mlock(run.p,run.locklen)) return 1;
        m->flags |= 2;
        return 0;
    case CF_SAMPLE: {
        if (run.test == SPLIT && mprotect(run.p+4096,4096,PROT_READ)) return 1;
        if (locked_bytes() != run.locklen || inspect_mapping(m,0,(uint64_t)run.test+1u)) return 1;
        if (run.test == SHORT && (m->locked != run.locklen || m->count != 2)) return 1;
        if (run.test == SPLIT && m->count != 3) return 1;
        if (run.test == FILE_EVIDENCE || run.test == ABSENT) {
            if (cf_check_mapping(m) != 1) return 1;
            if (run.test == FILE_EVIDENCE) m->file = 4096;
            else m->count = 0;
        }
        if (run.test == SECOND && !round_trip(run.p,run.len)) return 1;
        run.verdict = cf_check_mapping(m);
        if (capacity_mapping(1,*m) != (run.verdict == 2)) return 1;
        if (run.test == SECOND) {
            struct versions table[LOCAL_BLOCKS];
            if (run.verdict != 1 || !volatile_trial(run.p,run.len,table,LOCAL_BLOCKS)) return 1;
        } else if (run.test == FULL) {
            struct versions table[STABLE_BLOCKS];
            if (run.verdict != 2 || !volatile_trial(run.p,run.len,table,STABLE_BLOCKS)) return 1;
        } else if (run.test == AGAIN) {
            if (fresh_tenant(prior_completion,m->epoch,prior_completion,run.checked) ||
                !fresh_tenant(prior_completion,m->epoch,m->observed,run.checked)) return 1;
            struct versions table[2*STABLE_BLOCKS];
            if (run.verdict != 2 || !volatile_trial(run.p,run.len,table,STABLE_BLOCKS)) return 1;
        }
        run.measured = 1;
        return run.verdict != m->mode+1u;
    }
    case CF_UNLOCK:
        return munlock(run.p,run.locklen) != 0;
    case CF_UNMAP:
        if (munmap(run.p,run.len)) return 1;
        return inspect_mapping(m,1,0) || locked_bytes() != 0;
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

struct directory_entry { uint32_t id, version; };

static uint32_t replay_read(uint32_t n, uint32_t cursor, struct directory_entry src,
                            struct directory_entry evicted)
{
    const struct cf_progress_record e = {1,cursor,src.id,src.version,2,evicted.id,evicted.version,1};
    const uint32_t next = cf_progress(n,1,cursor,e);
    if (!next || cf_progress(n,1,next,e)) return 0;
    struct cf_progress_record bad = e;
    bad.attempt = 2;
    if (cf_progress(n,1,cursor,bad)) return 0;
    bad = e;
    bad.input = src.version-1;
    if (cf_progress(n,1,cursor,bad)) return 0;
    bad = e;
    bad.id ^= 1u;
    if (cf_progress(n,1,cursor,bad)) return 0;
    bad = e;
    bad.evict ^= 1u;
    if (cf_progress(n,1,cursor,bad)) return 0;
    bad = e;
    bad.verified = 0;
    return cf_progress(n,1,cursor,bad) ? 0 : next;
}

/* Replay directory entries only. The two endpoint payloads never coexist here. */
static int route_trial(uint32_t n)
{
    if (n != 384 && n != 1536) return 0;
    struct directory_entry a[1536], b[1536];
    uint32_t cursor = 1;
    for (uint32_t i=0; i<n; ++i) {
        a[i] = (struct directory_entry){i,1};
        b[i] = (struct directory_entry){n+i,1};
    }
    for (uint32_t pass=1; pass<=2; ++pass) {
        for (uint32_t i=0; i<n; ++i) {
            const uint32_t x = pass == 1 ? i : second_slot(n,0,i);
            if (x >= n || a[x].id != cf_visit(n,pass,0,i)) return 0;
            cursor = replay_read(n,cursor,a[x],(struct directory_entry){UINT32_MAX,0});
            if (!cursor) return 0;
            a[x].version = 2;
        }
        for (uint32_t i=0; i<n; ++i) {
            const uint32_t local = cf_visit(n,pass,0,i);
            const uint32_t remote = cf_visit(n,pass,1,i);
            const uint32_t x = pass == 1 ? i : second_slot(n,0,i);
            const uint32_t y = pass == 1 ? remote-n : second_slot(n,1,i);
            if (x >= n || y >= n || a[x].id != local || b[y].id != remote)
                return 0;
            cursor = replay_read(n,cursor,b[y],a[x]);
            if (!cursor) return 0;
            b[y] = a[x];
            a[x] = (struct directory_entry){remote,2};
        }
        for (uint32_t i=0; i<n; ++i)
            if (a[i].id/n != pass%2 || b[i].id/n != (pass-1)%2 ||
                a[i].version != 2 || b[i].version != 2) return 0;
    }
    if (cursor != 4*n+1 || fprintf(stderr,"reads=%u cursor=%u rejected=%u\n",
                                  cursor-1,cursor,6u*(cursor-1)) <= 0) return 0;
    return fprintf(stderr,"directory passes=2 exchanges=%u slots=%u scratch=0\n",2*n,n) > 0;
}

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

/* Only the original worker has the old mapping. The local request starts
 * the clock before sending its first byte to that worker. */
static int handoff(void)
{
    const size_t size = 3288334336ULL;
    int request[2], release[2];
    if (pipe(request) || pipe(release) || signal(SIGPIPE,SIG_IGN) == SIG_ERR) return 0;
    uint8_t *p = mmap(NULL,size,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
    if (p == MAP_FAILED || madvise(p,size,MADV_DONTFORK) || madvise(p,size,MADV_DONTDUMP) ||
        madvise(p,size,MADV_NOHUGEPAGE) || mlock(p,size) || locked_bytes() != size) return 0;
    memset(p,0x35,size);
    const volatile uint8_t *view = p;
    const pid_t child = fork();
    if (!child) {
        close(request[0]);
        close(release[1]);
        _exit(local_receiver(request[1],release[0]));
    }
    close(request[1]);
    close(release[0]);
    struct reclaim_time t = {0};
    int ok = child > 0 && read(request[0],&t.stop,sizeof t.stop) == (ssize_t)sizeof t.stop &&
        view[size-1] == 0x35 && stamp(&t.last);
    close(request[0]);
    explicit_bzero(p,size);
    for (size_t i=0; i<size; ++i) if (view[i]) ok = 0;
    if (!stamp(&t.erased) || munlock(p,size) || locked_bytes() || !stamp(&t.unlocked)) ok = 0;
    if (munmap(p,size) || !stamp(&t.removed)) ok = 0;
    if (ok && write(release[1],&t,sizeof t) != (ssize_t)sizeof t) ok = 0;
    close(release[1]);
    int status;
    return child > 0 && waitpid(child,&status,0) == child && WIFEXITED(status) &&
        WEXITSTATUS(status) == 0 && ok;
}

static int reclaim(void)
{
    const size_t size = 16777216;
    struct reclaim_time t = {0};
    uint8_t *p = mmap(NULL,size,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
    if (p == MAP_FAILED || madvise(p,size,MADV_DONTDUMP) || madvise(p,size,MADV_NOHUGEPAGE) ||
        mlock(p,size) || locked_bytes() != size) return 0;
    memset(p,0x35,size);
    const volatile uint8_t *view = p;
    if (!stamp(&t.stop) || view[size-1] != 0x35 || !stamp(&t.last)) return 0;
    explicit_bzero(p,size);
    for (size_t i=0; i<size; ++i) if (view[i]) return 0;
    if (!stamp(&t.erased) || munlock(p,size) || locked_bytes() ||
        !stamp(&t.unlocked) || munmap(p,size) || !stamp(&t.removed)) return 0;
    const pid_t child = fork();
    if (child < 0) return 0;
    if (!child) {
        uint8_t *q = mmap(NULL,size,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
        if (q == MAP_FAILED || madvise(q,size,MADV_DONTDUMP) || madvise(q,size,MADV_NOHUGEPAGE) ||
            mlock(q,size) || locked_bytes() != size) _exit(1);
        volatile uint8_t *fresh = q;
        for (size_t i=0; i<size; ++i) fresh[i] = 0xca;
        if (!stamp(&t.written)) _exit(2);
        size_t checked = 0;
        while (checked < size && fresh[checked] == 0xca) ++checked;
        if (!stamp(&t.checked) || !reclaim_ok(t,checked)) _exit(3);
        explicit_bzero(q,size);
        if (munlock(q,size) || munmap(q,size) || locked_bytes()) _exit(4);
        if (dprintf(STDERR_FILENO,"reclaim %zu %" PRIu64 " %" PRIu64 " %" PRIu64
                    " %" PRIu64 " %" PRIu64 " %" PRIu64 "\n",checked,t.last-t.stop,
                    t.erased-t.stop,t.unlocked-t.stop,t.removed-t.stop,t.written-t.stop,
                    t.checked-t.stop) < 0) _exit(5);
        _exit(0);
    }
    int status;
    return waitpid(child,&status,0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

/* Only the parent can publish a new loan. The old borrower shares this
   anonymous range, with no descriptor through which to reopen it. */
static int reloan(unsigned reason)
{
    const size_t size = 16777216;
    const uint64_t prior = 21u+2u*reason, current = prior+1u;
    uint8_t *p = mmap(NULL,size,PROT_READ|PROT_WRITE,MAP_SHARED|MAP_ANONYMOUS,-1,0);
    if (p == MAP_FAILED || madvise(p,size,MADV_DONTDUMP) ||
        mlock(p,size) || locked_bytes() != size) return 0;
    int action[2], reply[2];
    if (pipe(action) || pipe(reply)) return 0;
    const pid_t child = fork();
    if (child < 0) return 0;
    if (!child) {
        close(action[1]);
        close(reply[0]);
        memset(p,0x63,size);
        if (write(reply[1],&prior,sizeof prior) != (ssize_t)sizeof prior) _exit(1);
        unsigned char command;
        if (read(action[0],&command,1) != 1 || command > 1) _exit(2);
        _exit(command ? 3 : 0);
    }
    close(action[0]);
    close(reply[1]);
    unsigned refs = 1;
    uint64_t delayed;
    if (read(reply[0],&delayed,sizeof delayed) != (ssize_t)sizeof delayed || delayed != prior ||
        reloan_ok(reason,prior,current,current,refs,0,size)) return 0;
    const unsigned char command = (unsigned char)reason;
    if (reason == 2 ? kill(child,SIGKILL) != 0 : write(action[1],&command,1) != 1) return 0;
    int status;
    if (waitpid(child,&status,0) != child) return 0;
    if (reason == 2) {
        if (!WIFSIGNALED(status) || WTERMSIG(status) != SIGKILL) return 0;
    } else if (!WIFEXITED(status) || WEXITSTATUS(status) != (reason ? 3 : 0)) return 0;
    --refs;
    if (close(action[1]) || close(reply[0])) return 0;
    volatile uint8_t *view = p;
    for (size_t i=0; i<size; ++i) if (view[i] != 0x63) return 0;
    explicit_bzero(p,size);
    size_t scanned = 0;
    while (scanned < size && !view[scanned]) ++scanned;
    if (munlock(p,size)) return 0;
    const uint64_t locked = locked_bytes();
    if (reloan_ok(reason,prior,current,delayed,refs,locked,scanned) ||
        reloan_ok(reason,prior,current,current,refs,locked,size-1) ||
        !reloan_ok(reason,prior,current,current,refs,locked,scanned)) return 0;
    if (mlock(p,size) || locked_bytes() != size) return 0;
    for (size_t i=0; i<size; ++i) view[i] = 0x9c;
    if (reloan_ok(reason,prior,current,delayed,0,0,size)) return 0;
    for (size_t i=0; i<size; ++i) if (view[i] != 0x9c) return 0;
    explicit_bzero(p,size);
    if (munlock(p,size) || munmap(p,size) || locked_bytes()) return 0;
    return fprintf(stderr,"reloan %u %zu %u stale-rejected\n",reason,scanned,refs) > 0;
}

static int budget_examples(uint32_t k)
{
    const uint64_t cap = k*1073741824ULL, pinned = k*822083584ULL;
    struct pool_limits l = {cap,cap,cap,0,pinned,pinned,0,0,
                            k*33554432ULL,k*33554432ULL,k*50331648ULL,1};
    if (!pool_fits(k,l)) return 0;
    l.soft -= 4096;
    if (pool_fits(k,l)) return 0;
    l.soft = pinned;
    ++l.process;
    if (pool_fits(k,l)) return 0;
    --l.process;
    l.swap = 1;
    if (pool_fits(k,l)) return 0;
    l.swap = 0;
    --l.ancestor;
    if (pool_fits(k,l)) return 0;
    ++l.ancestor;
    l.extra = 4096;
    l.prior = 4096;
    l.soft = l.hard = pinned+8192;
    if (!pool_fits(k,l)) return 0;
    l.prior = UINT64_MAX;
    return !pool_fits(k,l);
}

static int large_cycle(unsigned epoch)
{
    const size_t size = 3288334336ULL;
    if (locked_bytes()) return 0;
    uint8_t *p = mmap(NULL,size,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
    if (p == MAP_FAILED) return 0;
    struct cf_mapping m = {.mode=4,.pid=(uint64_t)getpid(),.epoch=epoch,
        .base=(uintptr_t)p,.need=size,.flags=3};
    int ok = !madvise(p,size,MADV_DONTDUMP) && !madvise(p,size,MADV_NOHUGEPAGE) &&
             !madvise(p,size,MADV_DONTFORK);
    volatile uint8_t *view = p;
    if (ok && epoch == 2) {
        size_t checked = 0;
        while (checked < size && !view[checked]) ++checked;
        ok = capacity_fresh(1,epoch,epoch,checked) && !capacity_fresh(1,epoch,1,checked) &&
             !capacity_fresh(1,epoch,epoch,size-1);
    }
    for (size_t i=0; ok && i<4; ++i)
        ok = cf_touch(p+i*822083584,200704,90) == 200704;
    const int pinned = ok && !mlock(p,size);
    ok = pinned && locked_bytes() == size && !inspect_mapping(&m,0,epoch) &&
         capacity_mapping(4,m);
    if (ok) {
        const unsigned char tag = epoch == 1 ? 0x35 : 0xca;
        memset(p,tag,size);
        for (size_t i=0; i<size; ++i) if (view[i] != tag) { ok = 0; break; }
        m = (struct cf_mapping){.mode=4,.pid=(uint64_t)getpid(),.epoch=epoch,
            .base=(uintptr_t)p,.need=size,.flags=3};
        ok = ok && !inspect_mapping(&m,0,epoch) && capacity_mapping(4,m);
    }
    if (pinned) {
        explicit_bzero(p,size);
        for (size_t i=0; i<size; ++i) if (view[i]) { ok = 0; break; }
        if (munlock(p,size)) ok = 0;
    }
    if (munmap(p,size) || inspect_mapping(&m,1,0) || locked_bytes()) return 0;
    return ok && printf("large %u %zu %" PRIu64 " %" PRIu64 " %" PRIu64 " released\n",
                         epoch,size,m.rss,m.locked,m.swap) > 0;
}

int main(int argc, char **argv)
{
    if (!budget_examples(1) || !budget_examples(4)) return 28;
    struct rlimit lim;
    if (argc != 2 || sysconf(_SC_PAGESIZE) != 4096 || getrlimit(RLIMIT_MEMLOCK,&lim)) return 20;
    if (!strcmp(argv[1],"handoff")) {
        alarm(90);
        return lim.rlim_cur == 3288334336ULL && lim.rlim_max == lim.rlim_cur &&
            !locked_bytes() && handoff() ? 0 : 31;
    }
    if (!strcmp(argv[1],"large")) {
        if (lim.rlim_cur != 3288334336ULL || lim.rlim_max != lim.rlim_cur || locked_bytes())
            return 20;
        if (!route_trial(1536)) return 25;
        if (!capacity_fits(4,16777216) || once(SECOND,16777216) || run.verdict != 1 ||
            capacity_fits(4,6442450944ULL) || locked_bytes()) return 29;
        if (puts("single refused 6442450944") < 0 || !large_cycle(1) || !large_cycle(2)) return 30;
        return fflush(stdout) != 0 || ferror(stderr);
    }
    if (lim.rlim_cur != 822083584 || lim.rlim_max != 822083584) return 20;
    if (!strcmp(argv[1],"small")) {
        if (!reclaim()) return 26;
        for (unsigned reason=0; reason<3; ++reason) if (!reloan(reason)) return 27;
        for (unsigned i = FIRST; i <= SECOND; ++i) {
            const int rc = once((enum scenario)i,16777216);
            if (rc) return rc;
        }
        if (once(SECOND,805306369) || once(SECOND,1610612736)) return 23;
    } else if (!strcmp(argv[1],"full")) {
        if (!route_trial(384)) return 25;
        if (once(FULL,822083584) || run.verdict != 2) return 21;
        prior_completion = run.m.observed;
        if (once(AGAIN,822083584) || run.verdict != 2 || run.checked != run.len) return 21;
        const uint64_t current = run.m.epoch;
        for (unsigned i=0; i<3; ++i) {
            const uint64_t observed = i ? run.m.observed : prior_completion;
            const size_t checked = run.checked - (i == 1 ? 1u : 0u);
            const unsigned accepted = fresh_tenant(prior_completion,current,observed,checked);
            if (accepted != (unsigned)(i == 2) ||
                printf("%" PRIu64 " %" PRIu64 " %" PRIu64 " %zu %u\n",
                       prior_completion,current,observed,checked,accepted) < 0) return 24;
        }
    } else return 22;
    return ferror(stdout) || fflush(stdout) != 0 || ferror(stderr);
}
