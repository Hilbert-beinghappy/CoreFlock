// SPDX-License-Identifier: AGPL-3.0-only
#define _POSIX_C_SOURCE 200809L
#include "job.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>

static void require(int ok)
{
    if (!ok) exit(1);
}

/* Each client owns only one end of a fresh local socket. */
static void client(int fd, unsigned i)
{
    const char *submit = "{\"v\":1,\"op\":\"submit\",\"request\":\"7\"}\n";
    const char *status = "{\"v\":1,\"op\":\"status\",\"request\":\"7\"}\n";
    const char *command = i == 0 || i == 3 ? submit : status;
    size_t n = strlen(command);
    require(send(fd, command, n, 0) == (ssize_t)n);
    if (i != 0) {
        char response[256];
        ssize_t got = recv(fd, response, sizeof response, 0);
        require(got > 0 && got < (ssize_t)sizeof response);
        require(write(1, response, (size_t)got) == got);
    }
    _exit(0);
}

static void joined(pid_t child)
{
    int status;
    require(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
}

int main(int argc, char **argv)
{
    int ctx[2], input[2], output[2];
    require(argc == 2 && pipe(ctx) == 0 && pipe(input) == 0 && pipe(output) == 0);
    pid_t worker = fork();
    require(worker >= 0);
    if (!worker) {
        require(dup2(ctx[0], 3) == 3 && dup2(input[0], 0) == 0 && dup2(output[1], 1) == 1);
        if (ctx[0] != 3) close(ctx[0]);
        close(ctx[1]);
        close(input[0]); close(input[1]);
        close(output[0]); close(output[1]);
        execl(argv[1], argv[1], (char *)NULL);
        _exit(1);
    }
    close(ctx[0]); close(input[0]); close(output[1]);
    FILE *stream = fdopen(output[0], "r");
    require(stream != NULL);
    for (unsigned i = 0; i < 4; ++i) {
        int fd[2];
        require(socketpair(AF_UNIX, SOCK_SEQPACKET, 0, fd) == 0);
        pid_t peer = fork();
        require(peer >= 0);
        if (!peer) {
            close(fd[0]); close(ctx[1]); close(input[1]); close(output[0]);
            client(fd[1], i);
        }
        close(fd[1]);
        if (!i) joined(peer);
        char request[129], result[256];
        ssize_t n = recv(fd[0], request, sizeof request, 0);
        require(n > 0 && n < (ssize_t)sizeof request);
        struct job_context c = {{2,i+1,i+1,99,100,3,3,4,4,0,5,6,1,1,0,4097,1,4096,1,1},8};
        if (i == 1) c.principal = 9;
        require(write(ctx[1], &c, sizeof c) == (ssize_t)sizeof c);
        require(write(input[1], request, (size_t)n) == n);
        require(fgets(result, sizeof result, stream) != NULL && strchr(result, '\n') != NULL);
        if (i == 0) {
            require(write(1, result, strlen(result)) == (ssize_t)strlen(result));
        } else {
            require(send(fd[0], result, strlen(result), 0) == (ssize_t)strlen(result));
            joined(peer);
        }
        close(fd[0]);
    }
    close(input[1]); close(ctx[1]);
    require(fgetc(stream) == EOF && feof(stream) && !ferror(stream));
    require(fclose(stream) == 0);
    joined(worker);
    return 0;
}
