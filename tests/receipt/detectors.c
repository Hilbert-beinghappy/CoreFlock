#ifdef BAD_ABI
#include "cf_receipt.h"
_Static_assert(sizeof(struct cf_receipt) == 36, "intentional receipt ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
