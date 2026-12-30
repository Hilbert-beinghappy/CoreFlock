#ifdef BAD_ABI
#include "cf_lane.h"
_Static_assert(sizeof(uint32_t) == 8, "intentional lane ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
