#ifdef BAD_ABI
#include "cf_hello.h"
_Static_assert(sizeof(struct cf_hello) == 84, "intentional hello ABI mismatch");
#else
#include "../ledger/detectors.c"
#endif
