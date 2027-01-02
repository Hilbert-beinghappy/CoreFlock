// SPDX-License-Identifier: AGPL-3.0-only
#define _GNU_SOURCE
#include "../record/input.h"
#include "ping.h"
#include "live.h"
#include "cf_visit.h"
#include "cf_progress.h"
#include <pthread.h>
#include <poll.h>
#include <fcntl.h>
#include <limits.h>
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

struct deadline { uint64_t start; uint32_t budget; };

static int sample_ms(uint64_t *ms)
{
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC,&t) || t.tv_sec < 0 ||
        (uint64_t)t.tv_sec > (UINT64_MAX-999)/1000) return 0;
    *ms = (uint64_t)t.tv_sec*1000 + (uint64_t)t.tv_nsec/1000000;
    return 1;
}

static int wait_ms(struct deadline limit)
{
    uint64_t now;
    if (!sample_ms(&now) || limit.budget > INT_MAX) return 0;
    return (int)remaining(limit.start,now,limit.budget);
}

static pthread_mutex_t meter_lock = PTHREAD_MUTEX_INITIALIZER;

/* Reserve in the same order as the shared monotonic observations. */
static uint32_t reserve(struct meter *meter, struct deadline limit, unsigned lane, size_t size)
{
    if (pthread_mutex_lock(&meter_lock)) return 2;
    uint64_t now;
    uint32_t permit;
    if (lane > 1 || size > (lane ? 16384u : 1024u) || !sample_ms(&now) ||
        !remaining(limit.start,now,limit.budget))
        permit = meter->window ? formal_charge(&meter->formal,1,meter->window,0,30000,1,0,0) :
                                 cf_permit(&meter->state,0,0,0,1);
    else if (meter->window) permit = window_charge(meter,now,lane,(uint32_t)size);
    else permit = charge(meter,now,lane,(uint32_t)size);
    if (pthread_mutex_unlock(&meter_lock)) _exit(3);
    return permit;
}

struct poll_times { uint64_t lane[2], sleep; };
static _Thread_local struct poll_times waits;
static int report_samples;

static int sample_ns(uint64_t *ns)
{
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC,&t) || t.tv_sec < 0 ||
        (uint64_t)t.tv_sec > (UINT64_MAX-999999999)/1000000000) return 0;
    *ns = (uint64_t)t.tv_sec*1000000000 + (uint64_t)t.tv_nsec;
    return 1;
}

static int timed_poll(struct pollfd *event, int timeout, uint64_t *total)
{
    if (!total) return poll(event,event ? 1u : 0u,timeout);
    uint64_t first,last;
    if (!sample_ns(&first)) { errno = EIO; return -1; }
    int rc = poll(event,event ? 1u : 0u,timeout);
    int saved = errno;
    if (!sample_ns(&last) || (*total = wait_add(*total,first,last)) == UINT64_MAX) {
        errno = EIO;
        return -1;
    }
    errno = saved;
    return rc;
}

/* All calls for one paired exchange share a single monotonic start. */
static int io(struct deadline limit, struct meter *meter, unsigned lane, int fd, void *buf, size_t size, int send_bytes)
{
    unsigned char *p = buf;
    const int flags = fcntl(fd,F_GETFL);
    if (flags < 0 || (!(flags & O_NONBLOCK) && fcntl(fd,F_SETFL,flags | O_NONBLOCK))) return 0;
    struct pollfd event = {fd,send_bytes ? POLLOUT : POLLIN,0};
    while (size) {
        const int left = wait_ms(limit);
        if (!left) return 0;
        if (lane > 1) return 0;
        const int ready = timed_poll(&event,left,meter ? &waits.lane[lane] : NULL);
        if (ready < 0 && errno == EINTR) continue;
        if (ready != 1 || !(event.revents & event.events) ||
            (event.revents & (POLLERR | POLLNVAL)) || !wait_ms(limit)) return 0;
        size_t request = size;
        if (meter && send_bytes)
            request = meter->credit ? credit_request(lane,size) :
                      meter->window ? window_request(lane,size) : burst(meter->spaced,lane,size);
        if (meter && send_bytes) {
            const uint32_t permit = reserve(meter,limit,lane,request);
            if (permit == 2) return 0;
            if (!permit) {
                if (timed_poll(NULL,1,&waits.sleep) < 0 && errno != EINTR) return 0;
                continue;
            }
        }
        const ssize_t got = send_bytes ? write(fd,p,request) : read(fd,p,request);
        if (got < 0 && (errno == EINTR || errno == EAGAIN)) continue;
        if (got <= 0 || (size_t)got > request) return 0;
        if (meter) {
            /* Each lane has one reader and one writer with separate counters. */
            uint64_t *sum = send_bytes ? &meter->bytes[lane] : &meter->received[lane];
            if ((uint64_t)got > UINT64_MAX-*sum) return 0;
            *sum += (uint64_t)got;
        }
        p += (size_t)got;
        size -= (size_t)got;
    }
    return wait_ms(limit) > 0;
}

struct streams { int cr,cw,dr,dw; };

static int both(struct deadline limit, struct meter *meter, struct streams f, void *c, void *d, size_t size, int tx)
{
    return io(limit,meter,0,tx ? f.cw : f.cr,c,size,tx) && io(limit,meter,1,tx ? f.dw : f.dr,d,size,tx);
}

#include "objects.h"

struct local_loop {
    int fd[5][2];
    int result;
};

static void *serve(void *arg)
{
    struct local_loop *loop = arg;
    int (*p)[2] = loop->fd;
    loop->result = cf_resident(p[0][0],p[1][1],p[2][0],p[3][0],p[4][0]);
    if (close(p[1][1])) loop->result = 2;
    return NULL;
}

/* Both sinks stop consuming synthetic padding. Keep one pending write
   on the data lane while the independent control lane remains readable. */
static int pressure(struct streams f, struct meter *m, unsigned role, unsigned generation,
                    struct local_loop *loop, int report)
{
    unsigned char pad[16384] = {0};
    uint64_t start,last,now;
    unsigned blocked = 0;
    const unsigned period = report ? 5000u : 100u;
    const unsigned beats = report ? 24u : 1u;
    if (!sample_ms(&start)) return 0;
    uint64_t quiet = start;
    last = start;
    for (unsigned n=1; n<=beats; ++n) {
        const unsigned before = blocked;
        const uint64_t due = (uint64_t)n * period;
        for (;;) {
            if (!sample_ms(&now) || now < start || !remaining(last,now,30000) ||
                !channels_open(f)) return 0;
            struct pollfd w = {f.dw,POLLOUT,0};
            const int ready = poll(&w,1,0);
            if (ready < 0 || (ready && w.revents != POLLOUT)) return 0;
            if (!ready) {
                ++blocked;
                if (now-start >= due) break;
                if (poll(NULL,0,10) < 0 && errno != EINTR) return 0;
                continue;
            }
            const unsigned permit = reserve(m,(struct deadline){last,30000},1,sizeof pad);
            if (permit == 2) return 0;
            if (!permit) {
                if (poll(NULL,0,1) < 0 && errno != EINTR) return 0;
                continue;
            }
            const ssize_t written = write(f.dw,pad,sizeof pad);
            if (written < 0 && (errno == EINTR || errno == EAGAIN)) continue;
            if (written <= 0) return 0;
            m->bytes[1] += (uint64_t)written;
            if (!sample_ms(&quiet)) return 0;
        }
        struct deadline limit = {last,30000};
        struct ping request = packet(generation,n,role,8);
        const struct ping expected = packet(generation,n,3-role,8);
        const uint64_t sent = now;
        if (!io(limit,m,0,f.cw,&request,sizeof request,1) ||
            !io(limit,m,0,f.cr,&request,sizeof request,0) ||
            memcmp(&request,&expected,sizeof request) || !sample_ms(&now) || now < sent ||
            !renew(last,now,n,cf_decode32(request.seq),blocked > before,channels_open(f) != 0,0))
            return 0;
        if (report && (printf("renew %u %llu %llu %u %llu\n",n,(unsigned long long)(now-start),
            (unsigned long long)(now-sent),blocked-before,(unsigned long long)(m->bytes[1]-3248)) < 0 ||
            fflush(stdout))) return 0;
        last = now;
    }
    /* Local withdrawal must work without reading any queued payload. */
    struct pollfd w = {f.dw,POLLOUT,0};
    if (poll(&w,1,0) != 0 || m->bytes[1] <= 3248 || !sample_ms(&start)) return 0;
    if (report && (start < quiet || start-quiet < 65000 ||
        printf("quiet_ms=%llu\n",(unsigned long long)(start-quiet)) < 0)) return 0;
    if (cf_permit(&m->state,0,0,0,1) != 2 || cf_permit(&m->state,0,1,1,0) != 2 ||
        write(loop->fd[2][1],pad,1) != 1) return 0;
    struct pollfd stopped = {loop->fd[1][0],POLLIN,0};
    if (poll(&stopped,1,1000) != 1 || stopped.revents != POLLHUP ||
        !sample_ms(&now) || now < start || now-start >= 1000) return 0;
    if (!report) {
        /* Hold both offline sockets until each supervisor has observed withdrawal. */
        const struct deadline teardown = {now,1000};
        return io(teardown,NULL,0,f.cw,pad,1,1) && io(teardown,NULL,0,f.cr,pad,1,0);
    }
    return printf("withdraw_ms=%llu\n",(unsigned long long)(now-start)) > 0;
}

static int exchange(struct streams f, uint32_t role, uint32_t g, int report,
                    struct local_loop *loop)
{
    struct timespec start,bound;
    if (clock_gettime(CLOCK_MONOTONIC,&start)) return 1;
    struct deadline limit = {0,role == 1 ? 3000u : 30000u};
    if (!sample_ms(&limit.start)) return 1;
    struct meter mtr = {.start=limit.start,.previous=limit.start};
    if (report == 28 && plan.slots == 1536) mtr.window = plan.work+30000u;
    if (report == 28) mtr.credit = plan.credit;
    if (report == 39 || report == 40) { mtr.credit = 2; report -= 2; }
    else if (report == 37 || report == 38) mtr.credit = 1;
    if (report == 37 || report == 38) report -= 2;
    if (report == 35 || report == 36) {
        mtr.window = report == 35 ? 270000u : 1770000u;
        report -= 4;
    }
    const uint32_t other = 3u-role;
    const struct cf_pair key = authority(role,g);
    struct record c = emit_record(key,7,role,1), d = emit_record(key,7,role,2);
    if (role == 1 && !both(limit,&mtr,f,&c,&d,sizeof c,1)) return 1;
    if (!both(limit,&mtr,f,&c,&d,sizeof c,0)) return 1;
    const int hello = inspect_record(c,sizeof c,1,other,1,g) &&
        inspect_record(d,sizeof d,1,other,2,g);
    if (!hello) return 1;
    /* This diagnostic has no allocation authority. */
    if (accept_records(key,7,other,c,d)) return 1;
    if (role == 2) {
        c = emit_record(key,7,role,1);
        d = emit_record(key,7,role,2);
        if (!both(limit,&mtr,f,&c,&d,sizeof c,1)) return 1;
    }
    if (clock_gettime(CLOCK_MONOTONIC,&bound)) return 1;
    if (report) {
        const long long ns = (bound.tv_sec-start.tv_sec)*1000000000LL + bound.tv_nsec-start.tv_nsec;
        if (ns < 0 || printf("handshake_ns=%lld\n",ns) < 0) return 1;
    }
    struct timespec begin = {0};
    unsigned pending = 0;
    for (unsigned n=1; n<=200; ++n) {
        const int first = (n%2 == 1) == (role == 1);
        struct ping x = packet(g,n,role,1), y = packet(g,n,role,2);
        limit.budget = 3000;
        if (pending) {
            if (!first || pending != n) return 1;
            pending = 0;
        } else {
            if (!sample_ms(&limit.start)) return 1;
            if (first && (n > 2 || clock_gettime(CLOCK_MONOTONIC,&begin) ||
                          !both(limit,&mtr,f,&x,&y,sizeof x,1))) return 1;
        }
        if (!both(limit,&mtr,f,&x,&y,sizeof x,0)) return 1;
        const int exchanged = match_pair(g,n,other,x,y);
        if (!exchanged) return 1;
        if (!first) {
            const unsigned bytes = reply_bytes(n);
            struct ping ctrl[2] = {packet(g,n,role,1)};
            struct ping data[2] = {packet(g,n,role,2)};
            uint64_t next = 0;
            if (bytes == sizeof ctrl) {
                pending = n+1;
                ctrl[1] = packet(g,pending,role,1);
                data[1] = packet(g,pending,role,2);
                if (!sample_ms(&next) || clock_gettime(CLOCK_MONOTONIC,&begin)) return 1;
            }
            if (!both(limit,&mtr,f,ctrl,data,bytes,1)) return 1;
            if (pending) limit.start = next;
        } else if (report) {
            struct timespec end;
            if (clock_gettime(CLOCK_MONOTONIC,&end)) return 1;
            const long long ns = (end.tv_sec-begin.tv_sec)*1000000000LL + end.tv_nsec-begin.tv_nsec;
            if (ns < 0 || printf("%u %lld\n",n,ns) < 0) return 1;
        }
        if (n == 1) {
            struct cf_completion m = binding_ticket(hello != 0,exchanged != 0);
            unsigned char phase;
            if (!io(limit,NULL,0,loop->fd[0][1],&m,sizeof m,1) || !io(limit,NULL,0,loop->fd[1][0],&phase,1,0) ||
                phase != CF_IDLE) return 1;
            if (report && puts("IDLE") < 0) return 1;
        }
        struct pollfd reply = {loop->fd[1][0],POLLIN,0};
        if (poll(&reply,1,0) != 0) return 1;
    }
    if (pending || mtr.bytes[0] != 3248 || mtr.bytes[1] != 3248) return 1;
    if (report == 22 || report == 23 || report == 33 || report == 34) {
        const unsigned n = report >= 33 ? 1536u : 384u;
        const int inject = report == 23 || report == 34;
        limit.budget = 15000;
        if (!sample_ms(&limit.start)) return 1;
        for (unsigned op=1; op<=3*n; ++op) {
            for (unsigned event=CF_REQUEST_RESERVED; event<=CF_SETTLED; ++event) {
                const int stale = inject && op == 2*n+1 && event == CF_REQUEST_RESERVED;
                const unsigned ticket = full_ticket(n,stale ? n+1 : op,event);
                struct cf_completion msg = {cf_encode32(ticket),cf_encode32(event),cf_encode32(1)};
                unsigned char phase;
                if (!ticket || !io(limit,NULL,0,loop->fd[0][1],&msg,sizeof msg,1)) return 1;
                if (stale) {
                    struct pollfd response = {loop->fd[1][0],POLLIN,0};
                    const int left = wait_ms(limit);
                    if (!left || poll(&response,1,left) != 1 || response.revents != POLLHUP ||
                        read(response.fd,&phase,1) != 0 || printf("stale %u %u stopped\n",op,n+1) < 0) return 1;
                    return fflush(stdout) != 0;
                }
                if (!io(limit,NULL,0,loop->fd[1][0],&phase,1,0) ||
                    phase != (event == CF_SETTLED ? CF_IDLE : event+1)) return 1;
            }
        }
        if (inject || printf("sequence %u %u idle\n",3*n,full_ticket(n,3*n,5)) < 0) return 1;
        if (report == 33) return fflush(stdout) != 0;
    }
    if ((report == 0 || report == 2) && !matrix(f,&mtr,role,g,report || (report_samples && role == 1),report ? 16u : 1u)) return 1;
    if (report == 0 && !sustain(f,&mtr,role,g,3,1)) return 1;
    if (report >= 3 && report <= 5 && !sustain(f,&mtr,role,g,(unsigned)report-2u,32)) return 1;
    if ((report == 0 || report == 6) &&
        !swap_trial(f,&mtr,role,g,report,loop->fd[0][1],loop->fd[1][0])) return 1;
    if ((report == 0 || (report >= 9 && report <= 11)) &&
        !withheld_trial(f,&mtr,role,g,report,loop->fd[0][1],loop->fd[1][0])) return 1;
    if ((report == 12 || report == 13) &&
        !old_trial(f,&mtr,role,g,loop->fd[0][1],loop->fd[1][0],report == 13)) return 1;
    if ((report >= 14 && report <= 21) &&
        !interrupted_trial(f,&mtr,role,g,loop->fd[0][1],loop->fd[1][0],report)) return 1;
    if (report >= 26 && report != 28) {
        mtr.spaced = calibration_spacing((unsigned)report);
        report = (int)calibration_profile((unsigned)report);
    }
    if (report >= 25 && !locked_trial(f,&mtr,role,g,loop->fd[0][1],loop->fd[1][0],
                                      report == 28 ? plan.slots : report >= 29 ? 1536u : 384u,
                                      report == 28 ? plan.slots : report == 27 || report == 30 ? 96u :
                                      report == 26 || report == 29 ? 8u : 0u)) return 1;
    if (report == 24 && !sparse_trial(f,&mtr,role,g,loop->fd[0][1],loop->fd[1][0])) return 1;
    if ((report == 0 || report == 7) && !pressure(f,&mtr,role,g,loop,report)) return 1;
    if (report && printf("bytes=%llu,%llu\n",(unsigned long long)mtr.bytes[0],
                         (unsigned long long)mtr.bytes[1]) < 0) return 1;
    return fflush(stdout) != 0;
}

static int run(struct streams f, uint32_t role, uint32_t g, int report)
{
    if (report < 0 || report > 40) return 2;
    if (report == 28 && (!plan.work || !plan.fill || !plan.swap)) return 2;
    /* The existing resident may close earlier than the formal ceiling. */
    const unsigned profile = report >= 35 ? 32u-(unsigned)report%2u : (unsigned)report;
    alarm(report == 28 ? plan.work/1000u+30u : session_alarm(calibration_profile(profile)));
    report = (int)trial_workload((unsigned)report);
    struct local_loop loop = {0};
    pthread_t thread;
    unsigned count = 0;
    int rc = 1;
    for (; count<5; ++count) if (pipe(loop.fd[count])) goto finish;
    if (pthread_create(&thread,NULL,serve,&loop)) goto finish;
    rc = exchange(f,role,g,report,&loop);
    if (close(loop.fd[2][1])) _exit(3);
    loop.fd[2][1] = -1;
    if (pthread_join(thread,NULL)) _exit(3);
    loop.fd[1][1] = -1;
    if (loop.result != 1) rc = 1;
finish:
    for (unsigned i=0; i<count; ++i)
        for (unsigned j=0; j<2; ++j)
            if (loop.fd[i][j] >= 0 && close(loop.fd[i][j])) rc = 1;
    return rc;
}

static int check(unsigned stale, int mode)
{
    int c[2],d[2];
    if (socketpair(AF_UNIX,SOCK_STREAM,0,c) || socketpair(AF_UNIX,SOCK_STREAM,0,d)) return 1;
    const pid_t pid = fork();
    if (pid < 0) return 1;
    if (!pid) {
        close(c[0]);
        close(d[0]);
        _exit(run((struct streams){c[1],c[1],d[1],d[1]},2,6+stale,mode));
    }
    close(c[1]);
    close(d[1]);
    const int rc = run((struct streams){c[0],c[0],d[0],d[0]},1,6,mode);
    close(c[0]);
    close(d[0]);
    int status;
    return waitpid(pid,&status,0) != pid || !WIFEXITED(status) ||
        WEXITSTATUS(status) != (int)stale || rc != (int)stale;
}

/* Rehearse the directory without claiming any payload reads. */
static int audit_check(unsigned n)
{
    unsigned ca = 1, cb = 1;
    const uint64_t frame = 2097152 + 128*48;
    for (unsigned op=1; op<=3*n; ++op) {
        const uint64_t back = op > n ? frame : 0;
        if (transfer_step(n,1,ca,op,frame-1,back) || transfer_step(n,2,cb,op,back,frame+1) ||
            transfer_step(n,1,ca,op+1,frame,back) || transfer_step(n,2,cb,op,back+1,frame)) return 1;
        ca = transfer_step(n,1,ca,op,frame,back);
        cb = transfer_step(n,2,cb,op,back,frame);
        if (!ca || ca != cb || transfer_step(n,1,ca,op,frame,back) ||
            transfer_step(n,2,cb,op,back,frame)) return 1;
    }
    return ca != 3*n+1 || cb != ca;
}

static int route_width(unsigned n)
{
    if ((n != 384 && n != 1536) || audit_check(n)) return 1;
    unsigned a[1536], b[1536], cursor = 1;
    for (unsigned i=0; i<n; ++i) {
        a[i] = i;
        b[i] = pool_block(n,i+1,1);
    }
    for (unsigned pass=1; pass<=2; ++pass) {
        for (unsigned side=0; side<=1; ++side) {
            for (unsigned i=0; i<n; ++i) {
                const unsigned x = full_slot(n,1,pass,i), y = full_slot(n,2,pass,i);
                const unsigned op = n*pass+1+i;
                if (x >= n || y >= n || a[x] != pool_block(n,op,1) ||
                    b[y] != pool_block(n,op,2)) return 1;
                const unsigned id = side ? b[y] : a[x];
                if (id != cf_visit(n,pass,side,i)) return 1;
                struct cf_progress_record e = {3,cursor,id,pass,2,side ? a[x] : UINT32_MAX,2*side,1};
                cursor = cf_progress(n,3,cursor,e);
                if (!cursor || cf_progress(n,3,cursor,e)) return 1;
                if (side) {
                    b[y] = a[x];
                    a[x] = id;
                }
            }
        }
    }
    return cursor != 4*n+1;
}

static int route_check(void)
{
    return route_width(384) || route_width(1536);
}

static int stalled(void)
{
    int p[2];
    struct deadline limit = {0,25};
    unsigned char buf[2] = {0};
    if (pipe(p)) return 1;
    const int failed = write(p[1],"x",1) != 1 || !sample_ms(&limit.start) ||
        io(limit,NULL,0,p[0],buf,sizeof buf,0) || buf[0] != 'x' || wait_ms(limit) != 0;
    return close(p[0]) || close(p[1]) || failed;
}

int main(int argc, char **argv);
/* One disposable, offline worker. Only a one-byte release request is accepted. */
static int host_return_trial(void)
{
    const size_t len = 3288334336ULL;
    struct rlimit lim;
    if (sysconf(_SC_PAGESIZE) != 4096 || getrlimit(RLIMIT_MEMLOCK,&lim) ||
        lim.rlim_cur != len || lim.rlim_max != len || locked_bytes()) return 1;
    unsigned char *p = mmap(NULL,len,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
    if (p == MAP_FAILED) return 1;
    const uintptr_t base = (uintptr_t)p;
    int ok = !madvise(p,len,MADV_DONTDUMP) && !madvise(p,len,MADV_NOHUGEPAGE) &&
        !madvise(p,len,MADV_DONTFORK);
    for (unsigned i=0; ok && i<4; ++i)
        ok = cf_touch(p+i*822083584ULL,200704,90) == 200704;
    const int pinned = ok && !mlock(p,len);
    unsigned char command = 0;
    ok = pinned && pool_snapshot(4,base,1,0) && scan_pool(1536,p,0) &&
        puts("HOST_READY") >= 0 && !fflush(stdout) && read(0,&command,1) == 1 &&
        host_release_command(locked_bytes(),1,command);
    if (ok) ok = puts("HOST_STOP") >= 0 && !fflush(stdout);
    if (pinned) {
        explicit_bzero(p,len);
        for (size_t i=0; i<len; i+=4096)
            if (((volatile unsigned char *)p)[i]) ok = 0;
        if (munlock(p,len)) ok = 0;
    }
    if (munmap(p,len) || !pool_snapshot(4,base,1,1)) return 1;
    return !ok || puts("HOST_UNLOCKED") < 0 || fflush(stdout);
}

int main(int argc, char **argv)
{
    if (argc == 2 && !strcmp(argv[1],"--host-return")) return host_return_trial();
    if (signal(SIGPIPE,SIG_IGN) == SIG_ERR) return 2;
    if (argc == 2 && !strcmp(argv[1],"--route-test")) return route_check();
    if (argc == 2 && !strcmp(argv[1],"--samples")) report_samples = 1;
    if (argc == 2 && !strcmp(argv[1],"--before-test")) return check(0,16);
    if (argc == 2 && !strcmp(argv[1],"--lost-promise-test")) return check(0,18);
    if (argc == 2 && !strcmp(argv[1],"--lost-settlement-test")) return check(0,19);
    if (argc == 2 && !strcmp(argv[1],"--promise-eof-test")) return check(0,20);
    if (argc == 2 && !strcmp(argv[1],"--publish-eof-test")) return check(0,21);
    if (argc == 2 && !strcmp(argv[1],"--sparse-test")) return check(0,24);
    if (argc == 2 && !strcmp(argv[1],"--large-sequence-test")) return check(0,33);
    if (argc == 2 && !strcmp(argv[1],"--large-stale-test")) return check(0,34);
    if (argc == 2 && !strcmp(argv[1],"--sequence-test")) return check(0,22);
    if (argc == 2 && !strcmp(argv[1],"--stale-sequence-test")) return check(0,23);
    if (argc == 2 && !strcmp(argv[1],"--prepared-test")) return check(0,17);
    if (argc == 2 && !strcmp(argv[1],"--half-test")) return check(0,14);
    if (argc == 2 && !strcmp(argv[1],"--truncated-test")) return check(0,15);
    if (argc == 2 && !strcmp(argv[1],"--old-content-test")) return check(0,13);
    if (argc == 2 && !strcmp(argv[1],"--old-version-test")) return check(0,12);
    if (argc == 2 && !strcmp(argv[1],"--wrong-page-test")) return check(0,11);
    if (argc == 2 && !strcmp(argv[1],"--corrupt-test")) return check(0,10);
    if (argc == 1 || report_samples) return stalled() || check(0,0) || check(1,0);
    if (argc != 3 && argc != 4 && argc != 10) return 2;
    const char *modes[] = {"objects","a2b","b2a","both","swap","pressure","swap-cal","withhold","corrupt","wrong-page","old-version","old-content","half","truncated","before","prepared","lost-promise","lost-settlement","promise-eof","publish-eof"};
    int mode = 1;
    if (argc == 10) {
        const int held = !strcmp(argv[3],"half-dependency");
        plan.withdraw = !strcmp(argv[3],"withdraw-a") ? 1u : !strcmp(argv[3],"withdraw-b") ? 2u : 0u;
        plan.loss = !strcmp(argv[3],"half-loss");
        plan.dependency = held || !strcmp(argv[3],"dependency");
        plan.credit = plan.withdraw || plan.loss || held || !strcmp(argv[3],"half-formal") ? 2u : !strcmp(argv[3],"credit-formal") ? 1u : 0u;
        plan.slots = plan.credit || !strcmp(argv[3],"large-formal") ? 1536u : 384u;
        if ((!plan.dependency && plan.slots == 384 && strcmp(argv[3],"formal")) || route_check()) return 2;
        unsigned args[6];
        for (unsigned i=0; i<6; ++i) {
            struct cf_decimal d = {0,0};
            for (const char *p=argv[i+4]; *p; ++p) d = cf_digit(d,(unsigned char)*p);
            if (d.state != 1 || !d.value || d.value > UINT32_MAX) return 2;
            args[i] = (unsigned)d.value;
        }
        plan.work = plan.withdraw || plan.loss || plan.dependency ? dependency_work(plan.slots,args[0],args[1],args[2],args[3]) :
                    trial_work(plan.slots,args[0],args[1],args[2],args[3]);
        plan.fill = trial_stall(args[4]);
        plan.swap = trial_stall(args[5]);
        if (!plan.work || !plan.fill || !plan.swap) return 2;
        mode = 28;
    } else if (argc == 4) {
        mode = !strcmp(argv[3],"sparse") ? 24 : !strcmp(argv[3],"locked") ? 25 : 0;
        if (!strcmp(argv[3],"matched8")) mode = 26;
        if (!strcmp(argv[3],"matched96")) mode = 27;
        if (!strcmp(argv[3],"large8")) mode = 29;
        if (!strcmp(argv[3],"large96")) mode = 30;
        if (!strcmp(argv[3],"native8")) mode = 31;
        if (!strcmp(argv[3],"native96")) mode = 32;
        if (!strcmp(argv[3],"even8")) mode = 35;
        if (!strcmp(argv[3],"even96")) mode = 36;
        if (!strcmp(argv[3],"credit8")) mode = 37;
        if (!strcmp(argv[3],"credit96")) mode = 38;
        if (!strcmp(argv[3],"half8")) mode = 39;
        if (!strcmp(argv[3],"integrity")) plan.integrity = 1;
        if (!strncmp(argv[3],"pages",5) && argv[3][5] >= '1' &&
            argv[3][5] <= '5' && !argv[3][6]) plan.pages = (unsigned)(argv[3][5]-'0');
        plan.latency = !strcmp(argv[3],"touch-a") ? 1u : !strcmp(argv[3],"touch-b") ? 2u : 0u;
        if (plan.latency || plan.pages || plan.integrity || !strcmp(argv[3],"half96")) mode = 40;
        for (size_t i=0; i<sizeof modes/sizeof *modes; ++i) if (!strcmp(argv[3],modes[i])) mode = (int)i+2;
        if (!mode) return 2;
    }
    const unsigned role = !strcmp(argv[1],"A") ? 1u : !strcmp(argv[1],"B") ? 2u : 0u;
    uint32_t g = 0;
    for (const char *p=argv[2]; *p; ++p) {
        if (*p < '0' || *p > '9') return 2;
        const unsigned digit = (unsigned)(*p-'0');
        if (g > (UINT32_MAX-digit)/10u) return 2;
        g = g*10u + digit;
    }
    if (!role || !g) return 2;
    const struct streams streams = {3,4,5,6};
    if (plan.withdraw == role) {
        int pair[2];
        alarm(plan.work/1000u+30u);
        if (socketpair(AF_UNIX,SOCK_STREAM,0,pair)) return 1;
        const pid_t child = fork();
        if (child < 0) return 1;
        if (!child) {
            close(pair[0]);
            local_fd = pair[1];
            _exit(run(streams,role,g,mode));
        }
        close(pair[1]);
        unsigned char ready;
        const int ok = read(pair[0],&ready,1) == 1 && ready == 1 &&
            !local_receiver(pair[0],pair[0]) && write(pair[0],&ready,1) == 1;
        close(pair[0]);
        int status;
        return waitpid(child,&status,0) != child || !WIFEXITED(status) ||
               WEXITSTATUS(status) || !ok;
    }
    if (plan.loss && role == 2) {
        /* Only the child ever owns pool pages. The witness keeps the TLS pipes. */
        alarm(plan.work/1000u+30u);
        const pid_t child = fork();
        if (child < 0) return 1;
        if (!child) _exit(run(streams,role,g,mode));
        int status;
        struct deadline d = {0,30000};
        struct ping notice = packet(g,1537,2,11);
        if (waitpid(child,&status,0) != child || !WIFEXITED(status) || WEXITSTATUS(status) ||
            !sample_ms(&d.start) || !io(d,NULL,0,streams.cw,&notice,sizeof notice,1)) return 1;
        return printf("provider-exited %u 16\n",g) < 0;
    }
    return run(streams,role,g,mode);
}
