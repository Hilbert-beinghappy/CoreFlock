#ifdef BAD_ABI
#include "cf_pace.h"
_Static_assert(sizeof(struct cf_pace) == 7, "intentional pace ABI mismatch");
#else
#include "../ledger/detectors.c"
#endif
