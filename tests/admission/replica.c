// SPDX-License-Identifier: AGPL-3.0-only
#define _GNU_SOURCE
#include "cf_replica.h"
#include <dlfcn.h>
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/random.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum { PAGE = 4096, CASES = 20 };
struct page { unsigned id, version, length; unsigned char data[PAGE]; };
static unsigned char *(*digest)(const unsigned char *, size_t, unsigned char *);

static int stream(int fd, void *data, size_t count, int send_now)
{
    unsigned char *p = data;
    while (count) {
        if (send_now && nanosleep(&(struct timespec){0,2000000},NULL)) return 0;
        const ssize_t n = send_now ? write(fd,p,count) : read(fd,p,count);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0 || (size_t)n > count) return 0;
        p += (size_t)n;
        count -= (size_t)n;
    }
    return 1;
}

static unsigned valid(const struct page *p, const unsigned char expected[32])
{
    unsigned char actual[32];
    return p->id == 7 && p->version == 2 && p->length == PAGE &&
           digest(p->data,PAGE,actual) && !memcmp(actual,expected,32);
}

static void damage(struct page *p, unsigned fault)
{
    switch (fault) {
    case 0: p->data[2048] ^= 1u; break;
    case 1: memset(p->data,0xa7,PAGE); break;
    case 2: p->version = 1; break;
    case 3: p->id = 8; break;
    default: p->length = 2047; break;
    }
}

static int owner(int out, int in)
{
    struct page p = {7,2,PAGE,{0}};
    unsigned char expected[32], observed[32];
    if (getrandom(p.data,PAGE,0) != PAGE || !digest(p.data,PAGE,expected) ||
        !stream(out,p.data,PAGE,1)) return 1;
    unsigned isolated = 0, delivered = 0;
    for (unsigned i=0; i<CASES; ++i) {
        if (!stream(in,observed,32,0) || memcmp(observed,expected,32)) return 1;
        struct page received, candidate, resident;
        struct page *slots[] = {&p,&received,&candidate,&resident};
        unsigned stage = 0;
        while (stage < 4) {
            struct page *slot = slots[stage];
            if (stage) {
                *slot = *slots[stage-1];
                explicit_bzero(slots[stage-1],sizeof *slot);
            }
            if (stage == i/5) damage(slot,i%5);
            const unsigned next = cf_replica_stage(stage,valid(slot,expected));
            if (next == 5 && stage != i/5) return 1;
            stage = next;
        }
        if (stage != 5 || cf_replica_stage(stage,1) != 5) return 1;
        const unsigned current = valid(slots[i/5],expected);
        if (current || cf_replica(1,1,current,0,2,0,0) != CF_ISOLATE ||
            cf_replica(1,1,current,1,2,1,1) != CF_ISOLATE ||
            cf_replica(1,0,current,1,2,2,1) != CF_ISOLATE ||
            cf_replica(0,1,current,1,2,2,1) != CF_ISOLATE ||
            cf_replica(1,1,current,1,2,2,0) != CF_ISOLATE) return 1;
        ++isolated;
        explicit_bzero(slots[i/5],sizeof p);
        unsigned char request = (unsigned char)(i+1);
        if (cf_replica(1,1,current,1,2,2,!memcmp(observed,expected,32)) != CF_RETRANSMIT ||
            !stream(out,&request,1,1) || !stream(in,p.data,PAGE,0)) return 1;
        p.id = 7;
        p.version = 2;
        p.length = PAGE;
        if (cf_replica(1,1,valid(&p,expected),0,2,0,0) != CF_DELIVER) return 1;
        ++delivered;
    }
    explicit_bzero(&p,sizeof p);
    return isolated != CASES || delivered != CASES ||
           printf("isolated %u rechecked %u\n",isolated,delivered) < 0;
}

static int peer(int in, int out)
{
    unsigned char data[PAGE], hash[32], request;
    if (!stream(in,data,PAGE,0)) return 1;
    for (unsigned i=0; i<CASES; ++i) {
        if (!digest(data,PAGE,hash) || !stream(out,hash,32,1) ||
            !stream(in,&request,1,0) || request != i+1 || !stream(out,data,PAGE,1)) return 1;
    }
    explicit_bzero(data,sizeof data);
    return 0;
}

static int offline(void)
{
    int fd[2];
    if (socketpair(AF_UNIX,SOCK_STREAM,0,fd)) return 1;
    const pid_t pid = fork();
    if (pid < 0) return 1;
    if (!pid) { close(fd[0]); _exit(peer(fd[1],fd[1])); }
    close(fd[1]);
    const int rc = owner(fd[0],fd[0]);
    close(fd[0]);
    int status;
    return waitpid(pid,&status,0) != pid || !WIFEXITED(status) || WEXITSTATUS(status) || rc;
}

int main(int argc, char **argv)
{
    if (signal(SIGPIPE,SIG_IGN) == SIG_ERR) return 2;
    alarm(90);
    void *lib = dlopen("libcrypto.so.3",RTLD_NOW|RTLD_LOCAL);
    if (!lib) return 2;
    void *symbol = dlsym(lib,"SHA256");
    _Static_assert(sizeof digest == sizeof symbol, "Linux ABI");
    memcpy(&digest,&symbol,sizeof digest);
    if (!digest) return 2;
    int rc = 2;
    if (argc == 1) rc = offline();
    if (argc == 2 && !strcmp(argv[1],"A")) rc = owner(6,5);
    if (argc == 2 && !strcmp(argv[1],"B")) rc = peer(5,6);
    return dlclose(lib) ? 2 : rc;
}
