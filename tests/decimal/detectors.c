#ifdef BAD_ABI
#include "cf_decimal.h"
_Static_assert(sizeof(struct cf_decimal) == 24, "intentional decimal ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
