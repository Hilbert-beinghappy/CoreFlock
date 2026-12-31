// SPDX-License-Identifier: AGPL-3.0-only
#define _GNU_SOURCE
#include "cf_page_guard.h"
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>

static int transfer(int fd, unsigned char *p, size_t n, int sending)
{
    while (n) {
        const ssize_t r = sending ? write(fd,p,n) : read(fd,p,n);
        if (r < 0 && errno == EINTR) continue;
        if (r <= 0 || (size_t)r > n) return 0;
        p += (size_t)r;
        n -= (size_t)r;
    }
    return 1;
}

/* The one authorized page is the only permitted write to the data stream. */
static int offer(int fd, struct cf_admission v, unsigned char *page, unsigned *reads)
{
    const uint32_t width = cf_remote_page_width(v);
    if (!width) return 0;
    ++*reads;
    return transfer(fd,page,width,1) ? 1 : -1;
}

static int sender(int data, int control)
{
    struct cf_admission v = {1,2,2,99,100,3,3,4,4,0,5,6,0,1,0,8192,0,4096,1,1};
    unsigned reads = 0;
    unsigned char *p = mmap(NULL,8192,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
    if (p == MAP_FAILED) return 1;
    memset(p,0x5a,4096);
    for (unsigned i=0; i<4096; ++i) p[4096+i] = (unsigned char)(255u-p[i]);
    int ok = !mprotect(p,8192,PROT_NONE) && !offer(data,v,p,&reads);
    v.input = 1;
    v.ancestors = 0;
    ok = ok && !offer(data,v,p+4096,&reads) && !reads;
    if (munmap(p,8192) || !ok) return 1;
    unsigned char public_page[4096], ack = 0;
    memset(public_page,0x31,sizeof public_page);
    v.ancestors = 1;
    return offer(data,v,public_page,&reads) != 1 || reads != 1 ||
           !transfer(control,&ack,1,0) || ack != 1 ||
           puts("denied 2 reads 1 public 4096") < 0;
}

static int receiver(int data, int control)
{
    unsigned char page[4096], ack = 1;
    if (!transfer(data,page,sizeof page,0)) return 1;
    for (size_t i=0; i<sizeof page; ++i) if (page[i] != 0x31) return 1;
    return !transfer(control,&ack,1,1) || puts("received 4096 public") < 0;
}

static int offline(void)
{
    int f[2];
    if (socketpair(AF_UNIX,SOCK_STREAM,0,f)) return 1;
    const pid_t child = fork();
    if (child < 0) return 1;
    if (!child) {
        close(f[0]);
        _exit(receiver(f[1],f[1]));
    }
    close(f[1]);
    const int rc = sender(f[0],f[0]);
    close(f[0]);
    int status;
    return waitpid(child,&status,0) != child || !WIFEXITED(status) || WEXITSTATUS(status) || rc;
}

int main(int argc, char **argv)
{
    if (signal(SIGPIPE,SIG_IGN) == SIG_ERR) return 2;
    alarm(40);
    if (argc == 1) return offline();
    if (argc != 2) return 2;
    if (!strcmp(argv[1],"A")) return sender(6,3);
    if (!strcmp(argv[1],"B")) return receiver(5,4);
    return 2;
}
