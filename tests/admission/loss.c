// SPDX-License-Identifier: AGPL-3.0-only
#define _GNU_SOURCE
#include "cf_provider_loss.h"
#include <errno.h>
#include <arpa/inet.h>
#include <inttypes.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/random.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum { SIZE = 2097152, DEAD = 72 };
static int move_bytes(int fd, unsigned char *p, size_t n, int sending)
{
    while (n) {
        const size_t count = n > 16384 ? 16384 : n;
        if (sending && nanosleep(&(struct timespec){0,2000000},NULL)) return 0;
        const ssize_t r = sending ? write(fd,p,count) : read(fd,p,count);
        if (r < 0 && errno == EINTR) continue;
        if (r <= 0 || (size_t)r > count) return 0;
        p += (size_t)r;
        n -= (size_t)r;
    }
    return 1;
}

static unsigned char *allocate(void)
{
    unsigned char *p = mmap(NULL,SIZE,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
    if (p == MAP_FAILED || madvise(p,SIZE,MADV_DONTDUMP) || mlock(p,SIZE)) return NULL;
    return p;
}

static int consumer(int out, int in)
{
    if (cf_single_copy(CF_SNAPSHOT,16) || cf_single_copy(CF_REPLICATED,16) ||
        cf_single_copy(CF_REBUILD,7) || cf_single_copy(CF_VOLATILE,0) ||
        cf_single_copy(CF_VOLATILE,16) != CF_VOLATILE) return 1;
    unsigned char *p = allocate();
    if (!p) return 1;
    unsigned char ack = 0;
    uint32_t request[3] = {htonl(6),htonl(767),htonl(1)}, reply[3];
    const int ok = getrandom(p,SIZE,0) == SIZE &&
        move_bytes(out,(unsigned char *)request,sizeof request,1) && move_bytes(out,p,SIZE,1) &&
        move_bytes(in,(unsigned char *)reply,sizeof reply,0) && !memcmp(request,reply,sizeof reply);
    explicit_bzero(p,SIZE);
    if (munmap(p,SIZE) || !ok) return 1;
    unsigned char stop = 2;
    if (!move_bytes(out,&stop,1,1) || !move_bytes(in,&ack,1,0) || ack != DEAD) return 1;
    const struct cf_lost_range r = cf_confirmed_loss(6,ntohl(reply[0]),768,767,
        ntohl(reply[1]),1,ntohl(reply[2]));
    if (r.offset != 1608515584 || r.length != SIZE || r.version != 1 ||
        cf_lost_block(6,5,768,767,1).length || cf_rebuild_attempt(CF_VOLATILE,16,6,7) ||
        cf_rebuild_attempt(CF_REBUILD,15,6,6) || cf_rebuild_attempt(CF_REBUILD,15,6,7) != 7)
        return 1;
    return printf("lost %" PRIu64 " %u %u\n",r.offset,r.length,r.version) < 0;
}

static int provider(int in, int out)
{
    const pid_t pid = fork();
    if (pid < 0) return 1;
    if (!pid) {
        uint32_t record[3];
        if (!move_bytes(in,(unsigned char *)record,sizeof record,0) ||
            !ntohl(record[0]) || ntohl(record[1]) >= 768 || !ntohl(record[2])) _exit(1);
        unsigned char *p = allocate(), stop = 0;
        if (!p || !move_bytes(in,p,SIZE,0) || !move_bytes(out,(unsigned char *)record,sizeof record,1) ||
            !move_bytes(in,&stop,1,0) || stop != 2) _exit(1);
        _exit(DEAD);
    }
    int status;
    if (waitpid(pid,&status,0) != pid || !WIFEXITED(status) || WEXITSTATUS(status) != DEAD)
        return 1;
    unsigned char ack = DEAD;
    return !move_bytes(out,&ack,1,1);
}

int main(int argc, char **argv)
{
    if (signal(SIGPIPE,SIG_IGN) == SIG_ERR) return 2;
    alarm(80);
    if (argc == 2 && !strcmp(argv[1],"A")) return consumer(6,3);
    if (argc == 2 && !strcmp(argv[1],"B")) return provider(5,4);
    int fd[2];
    if (argc != 1 || socketpair(AF_UNIX,SOCK_STREAM,0,fd)) return 2;
    const pid_t pid = fork();
    if (pid < 0) return 1;
    if (!pid) {
        close(fd[0]);
        _exit(provider(fd[1],fd[1]));
    }
    close(fd[1]);
    const int rc = consumer(fd[0],fd[0]);
    close(fd[0]);
    int status;
    return waitpid(pid,&status,0) != pid || !WIFEXITED(status) || WEXITSTATUS(status) || rc;
}
