#ifdef BAD_ABI
#include "cf_decision.h"
_Static_assert(sizeof(uint32_t) == 8, "intentional decision ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
