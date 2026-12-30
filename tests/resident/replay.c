// SPDX-License-Identifier: AGPL-3.0-only
#define _POSIX_C_SOURCE 200809L
#include "resident.h"
#include <stdio.h>
#include <unistd.h>

static int simulate(unsigned fault)
{
    int p[5][2];
    for (unsigned i=0; i<5; ++i) if (pipe(p[i])) return 1;
    const unsigned events[] = {1,2,3,4,5,2,3,4,5,0};
    for (unsigned i=0; i<10; ++i) {
        const unsigned t = fault == 4 && i == 5 ? 2u : i+1u;
        const struct cf_completion m = {cf_encode32(t),cf_encode32(events[i]),cf_encode32(1)};
        if (write(p[0][1],&m,sizeof m) != (ssize_t)sizeof m) return 1;
    }
    if (fault && fault < 4 && write(p[fault+1][1],"x",1) != 1) return 1;
    if (cf_resident(p[0][0],p[1][1],p[2][0],p[3][0],p[4][0]) != 1) return 1;
    if (close(p[1][1])) return 1;
    unsigned char out[10];
    const ssize_t n = read(p[1][0],out,sizeof out);
    if (n != (fault == 4 ? 5 : fault ? 0 : 9)) return 1;
    if (!fault) for (ssize_t i=0; i<n; ++i) if (printf("%u\n",(unsigned)out[i]) < 0) return 1;
    for (unsigned i=0; i<5; ++i)
        if (close(p[i][0]) || (i != 1 && close(p[i][1]))) return 1;
    return 0;
}

int main(void)
{
    for (unsigned i=0; i<5; ++i) if (simulate(i)) return 1;
    return fflush(stdout) != 0;
}
