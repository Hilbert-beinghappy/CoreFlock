// SPDX-License-Identifier: AGPL-3.0-only
#define _POSIX_C_SOURCE 200809L
#include "resident.h"
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <time.h>
#include <unistd.h>

static int nonblocking(int fd)
{
    const int flags = fcntl(fd, F_GETFL);
    return flags >= 0 && fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0;
}

/* Use the same deadline across interrupted, partial and blocked operations. */
static int current(const struct timespec *start)
{
    struct timespec now;
    if (clock_gettime(CLOCK_MONOTONIC, &now) != 0 || now.tv_sec < start->tv_sec) return 0;
    const time_t elapsed = now.tv_sec - start->tv_sec;
    return elapsed < 7200 || (elapsed == 7200 && now.tv_nsec < start->tv_nsec);
}

static int transfer(struct pollfd p[5], const struct timespec *start,
                    unsigned char *bytes, size_t left, int sending)
{
    p[3].events = sending ? 0 : POLLIN;
    p[4].events = sending ? POLLOUT : 0;
    while (left != 0 && current(start)) {
        const int ready = poll(p, 5, 100);
        if (ready < 0 && errno == EINTR) continue;
        if (ready < 0 || p[0].revents || p[1].revents || p[2].revents ||
            (p[3].revents & (POLLERR | POLLNVAL)) ||
            (p[4].revents & (POLLERR | POLLNVAL | POLLHUP))) return 0;
        if (!sending && (p[3].revents & POLLHUP) && !(p[3].revents & POLLIN)) return 0;
        if (sending && (p[3].revents & POLLHUP)) return 0;
        if (sending ? !(p[4].revents & POLLOUT) : !(p[3].revents & POLLIN)) continue;
        if (!current(start)) return 0;
        const ssize_t n = sending ? write(p[4].fd, bytes, left) : read(p[3].fd, bytes, left);
        if (n < 0 && (errno == EINTR || errno == EAGAIN)) continue;
        if (n <= 0 || (size_t)n > left) return 0;
        bytes += (size_t)n;
        left -= (size_t)n;
    }
    return left == 0;
}

int cf_resident(int input, int output, int owner, int control, int data)
{
    struct timespec start;
    if (clock_gettime(CLOCK_MONOTONIC, &start) != 0 || start.tv_sec < 0 ||
        owner < 0 || control < 0 || data < 0 ||
        !nonblocking(input) || !nonblocking(output)) return 2;
    struct pollfd p[5] = {{owner,POLLIN,0},{control,POLLIN,0},{data,POLLIN,0},
                          {input,0,0},{output,0,0}};
    uint32_t phase = CF_BINDING;
    for (uint32_t ticket = 1; ; ++ticket) {
        struct cf_completion m;
        if (!transfer(p,&start,(unsigned char *)&m,sizeof m,0)) return 1;
        phase = cf_consume(phase,ticket,m,1);
        if (!phase) return 1;
        unsigned char reply = (unsigned char)phase;
        if (!transfer(p,&start,&reply,1,1)) return 1;
        if (ticket == UINT32_MAX) return 0;
    }
}

#ifndef CF_RESIDENT_TEST
int main(void)
{
    if (signal(SIGPIPE,SIG_IGN) == SIG_ERR) return 2;
    return cf_resident(0,1,3,4,5);
}
#endif
