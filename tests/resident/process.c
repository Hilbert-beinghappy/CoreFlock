// SPDX-License-Identifier: AGPL-3.0-only
#define _POSIX_C_SOURCE 200809L
#include "resident.h"
#include <poll.h>
#include <sys/wait.h>
#include <unistd.h>

static int exercise(const char *path, unsigned stop)
{
    int p[5][2];
    for (unsigned i=0; i<5; ++i) if (pipe(p[i])) return 1;
    const pid_t child = fork();
    if (child < 0) return 1;
    if (!child) {
        if (dup2(p[0][0],0) < 0 || dup2(p[1][1],1) < 0) _exit(40);
        for (int i=2; i<5; ++i) if (dup2(p[i][0],i+1) < 0) _exit(41);
        for (unsigned i=0; i<5; ++i)
            for (unsigned j=0; j<2; ++j) if (p[i][j] > 5) close(p[i][j]);
        execl(path,path,(char *)0);
        _exit(42);
    }
    for (unsigned i=0; i<5; ++i) if (close(p[i][i==1 ? 1 : 0])) return 1;
    for (unsigned i=1; i<=401; ++i) {
        const unsigned event = i == 1 ? 1 : 2+(i-2)%4;
        const struct cf_completion m = {cf_encode32(i),cf_encode32(event),cf_encode32(1)};
        const unsigned char *b = (const unsigned char *)&m;
        if (write(p[0][1],b,1) != 1 || write(p[0][1],b+1,11) != 11) return 1;
        unsigned char phase;
        if (read(p[1][0],&phase,1) != 1 || phase != (event == 5 ? 2 : event+1)) return 1;
    }
    if (write(p[0][1],"x",1) != 1 || close(p[stop][1])) return 1;
    struct pollfd wait = {p[1][0],POLLIN,0};
    if (poll(&wait,1,1000) != 1 || wait.revents != POLLHUP) return 1;
    int status;
    if (waitpid(child,&status,0) != child || !WIFEXITED(status) || WEXITSTATUS(status) != 1) return 1;
    for (unsigned i=0; i<5; ++i)
        if (i != stop && close(p[i][i==1 ? 0 : 1])) return 1;
    return 0;
}

int main(int argc, char **argv)
{
    alarm(10);
    if (argc != 2) return 1;
    for (unsigned i=0; i<5; ++i) if (i != 1 && exercise(argv[1],i)) return 1;
    return 0;
}
