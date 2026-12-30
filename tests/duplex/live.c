// SPDX-License-Identifier: AGPL-3.0-only
#include "live.h"
#include <stdio.h>
int main(void)
{
    for (unsigned h=0; h<2; ++h)
        for (unsigned x=0; x<2; ++x)
            for (unsigned g=0; g<2; ++g)
                if (printf("%u\n",cf_consume(CF_BINDING,1,binding_ticket(h!=0,x!=0),g)) < 0) return 1;
    const uint64_t samples[] = {0,1,2,2999,3000,3001,3002};
    for (unsigned i=0; i<7; ++i)
        if (printf("%u\n",remaining(1,samples[i],3000)) < 0) return 1;
    const unsigned times[] = {5,5,5,6,5,7};
    const unsigned lanes[] = {0,1,1,1,0,1};
    struct meter m = {.start=5,.previous=5};
    for (unsigned i=0; i<6; ++i)
        if (printf("%u\n",charge(&m,times[i],lanes[i],i<2 ? 48u : 16u)) < 0) return 1;
    const unsigned seq[] = {1,2,3,199,200};
    for (unsigned i=0; i<5; ++i)
        if (printf("%u\n",reply_bytes(seq[i])) < 0) return 1;
    return fflush(stdout) != 0;
}
