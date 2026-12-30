// SPDX-License-Identifier: AGPL-3.0-only
#include "job.h"
#include <stdio.h>
int main(int argc, char **argv)
{
    struct job_context c = {{1,2,2,99,100,3,3,4,4,0,5,6,1,1,0,4097,1,4096,1,1},8};
    if (argc == 2) {
        c.v.actor = 2;
        switch (argv[1][0]) {
        case 'a': break;
        case 'm': c.v.changes = 1; break;
        case 'i': c.v.image = 5; break;
        case 'q': c.v.ceiling--; break;
        case 'l': c.v.input = 0; break;
        case 'e': c.v.expiry = c.v.now; break;
        default: return 1;
        }
        return fwrite(&c, sizeof c, 1, stdout) != 1 || fflush(stdout) != 0;
    }
    for (unsigned i = 0; i < 12; ++i) {
        c.principal = i == 4 ? 9 : 8;
        c.v.actor = i == 11 ? 2 : 1;
        c.v.claimed = c.v.session = i+1;
        c.v.expiry = i == 5 ? 99 : 100;
        c.v.authorized = i != 6;
        c.v.ceiling = i == 3 ? 0 : 4097;
        if (fwrite(&c, sizeof c, 1, stdout) != 1) return 1;
    }
    return fflush(stdout) != 0;
}
