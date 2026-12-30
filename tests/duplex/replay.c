// SPDX-License-Identifier: AGPL-3.0-only
#define main duplex_entry
#include "peer.c"
#undef main
#include <stdio.h>

int main(void)
{
    if (duplex_entry(1,NULL)) return 1;
    for (unsigned n=0; n<=201; ++n) {
        for (unsigned s=1; s<=2; ++s) {
            const struct ping c = packet(6,n,s,1), d = packet(6,n,s,2);
            if (match_pair(6,n,s,d,c) || match_pair(6,n+1,s,c,d) ||
                match_pair(7,n,s,c,d) || match_pair(6,n,3-s,c,d)) return 1;
            if (printf("%d\n",match_pair(6,n,s,c,d)) < 0) return 1;
        }
    }
    return fflush(stdout) != 0;
}
