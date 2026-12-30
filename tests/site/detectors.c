#ifdef BAD_ABI
#include "cf_site.h"
_Static_assert(sizeof(struct cf_site) == 52, "intentional site ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
