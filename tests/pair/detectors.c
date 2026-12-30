#ifdef BAD_ABI
#include "cf_pair.h"
_Static_assert(sizeof(struct cf_pair) == 116, "intentional pair ABI mismatch");
#else
#include "../ledger/detectors.c"
#endif
