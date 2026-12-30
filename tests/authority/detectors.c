#ifdef BAD_ABI
#include "cf_authority.h"
_Static_assert(sizeof(uint32_t) == 8, "intentional authority ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
