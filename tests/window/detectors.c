#ifdef BAD_ABI
#include "cf_window.h"
_Static_assert(sizeof(uint32_t) == 8, "intentional window ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
