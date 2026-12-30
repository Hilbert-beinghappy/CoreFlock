#ifdef BAD_ABI
#include "cf_service.h"
_Static_assert(sizeof(struct cf_service) == 36, "intentional service ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
