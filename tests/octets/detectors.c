#ifdef BAD_ABI
#include "cf_octets.h"
_Static_assert(sizeof(struct cf_octets) == 5, "intentional octets ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
