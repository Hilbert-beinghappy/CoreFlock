#ifdef BAD_ABI
#include "cf_mapping.h"
_Static_assert(sizeof(struct cf_mapping) == 159, "intentional mapping ABI mismatch");
#else
#include "../ledger/detectors.c"
#endif
