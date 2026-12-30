// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_admission.h"
#include <stdio.h>

int main(void)
{
    struct cf_admission v = {1,2,2,99,100,3,3,4,4,0,5,6,1,1,0,4294967296ULL,1,4294967295ULL,1,1};
    for (unsigned i = 0; i < 23; ++i) {
        v.authorized = i != 4;
        if (fwrite(&v, sizeof v, 1, stdout) != 1) return 1;
    }
    return fflush(stdout) != 0;
}
