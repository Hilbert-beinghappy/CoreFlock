#ifdef BAD_ABI
#include "cf_admission.h"
_Static_assert(sizeof(struct cf_admission) == 168, "intentional admission ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
