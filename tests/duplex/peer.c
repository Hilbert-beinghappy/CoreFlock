// SPDX-License-Identifier: AGPL-3.0-only
#define _POSIX_C_SOURCE 200809L
#include "../record/input.h"
#include "ping.h"
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

/* One writer per pipe, absolute process alarm, no partial record delivery. */
static int io(int fd, void *buf, size_t size, int send_bytes)
{
    unsigned char *p = buf;
    while (size) {
        const ssize_t got = send_bytes ? write(fd,p,size) : read(fd,p,size);
        if (got < 0 && errno == EINTR) continue;
        if (got <= 0 || (size_t)got > size) return 0;
        p += (size_t)got;
        size -= (size_t)got;
    }
    return 1;
}

struct streams { int cr,cw,dr,dw; };

static int both(struct streams f, void *c, void *d, size_t size, int tx)
{
    return io(tx ? f.cw : f.cr,c,size,tx) && io(tx ? f.dw : f.dr,d,size,tx);
}

static int run(struct streams f, uint32_t role, uint32_t g, int report)
{
    alarm(45);
    const uint32_t other = 3u-role;
    const struct cf_pair key = authority(role,g);
    struct record c = emit_record(key,7,role,1), d = emit_record(key,7,role,2);
    if (role == 1 && !both(f,&c,&d,sizeof c,1)) return 1;
    if (!both(f,&c,&d,sizeof c,0) ||
        !inspect_record(c,sizeof c,1,other,1,g) ||
        !inspect_record(d,sizeof d,1,other,2,g)) return 1;
    /* This diagnostic has no allocation authority. */
    if (accept_records(key,7,other,c,d)) return 1;
    if (role == 2) {
        c = emit_record(key,7,role,1);
        d = emit_record(key,7,role,2);
        if (!both(f,&c,&d,sizeof c,1)) return 1;
    }
    for (unsigned n=1; n<=200; ++n) {
        const int first = (n%2 == 1) == (role == 1);
        struct ping x = packet(g,n,role,1), y = packet(g,n,role,2);
        struct timespec begin,end;
        if (first && (clock_gettime(CLOCK_MONOTONIC,&begin) || !both(f,&x,&y,sizeof x,1))) return 1;
        if (!both(f,&x,&y,sizeof x,0) || !match_pair(g,n,other,x,y)) return 1;
        if (!first) {
            x = packet(g,n,role,1);
            y = packet(g,n,role,2);
            if (!both(f,&x,&y,sizeof x,1)) return 1;
        } else if (report) {
            if (clock_gettime(CLOCK_MONOTONIC,&end)) return 1;
            const long long ns = (end.tv_sec-begin.tv_sec)*1000000000LL + end.tv_nsec-begin.tv_nsec;
            if (ns < 0 || printf("%u %lld\n",n,ns) < 0) return 1;
        }
    }
    return fflush(stdout) != 0;
}

static int check(unsigned stale)
{
    int c[2],d[2];
    if (socketpair(AF_UNIX,SOCK_STREAM,0,c) || socketpair(AF_UNIX,SOCK_STREAM,0,d)) return 1;
    const pid_t pid = fork();
    if (pid < 0) return 1;
    if (!pid) {
        close(c[0]);
        close(d[0]);
        _exit(run((struct streams){c[1],c[1],d[1],d[1]},2,6+stale,0));
    }
    close(c[1]);
    close(d[1]);
    const int rc = run((struct streams){c[0],c[0],d[0],d[0]},1,6,0);
    close(c[0]);
    close(d[0]);
    int status;
    return waitpid(pid,&status,0) != pid || !WIFEXITED(status) ||
        WEXITSTATUS(status) != (int)stale || rc != (int)stale;
}

int main(int argc, char **argv);
int main(int argc, char **argv)
{
    if (signal(SIGPIPE,SIG_IGN) == SIG_ERR) return 2;
    if (argc == 1) return check(0) || check(1);
    if (argc != 3) return 2;
    const unsigned role = !strcmp(argv[1],"A") ? 1u : !strcmp(argv[1],"B") ? 2u : 0u;
    uint32_t g = 0;
    for (const char *p=argv[2]; *p; ++p) {
        if (*p < '0' || *p > '9') return 2;
        const unsigned digit = (unsigned)(*p-'0');
        if (g > (UINT32_MAX-digit)/10u) return 2;
        g = g*10u + digit;
    }
    if (!role || !g) return 2;
    return run((struct streams){3,4,5,6},role,g,1);
}
