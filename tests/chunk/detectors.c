#ifdef BAD_ABI
#include "cf_chunk.h"
_Static_assert(sizeof(struct cf_chunk) == 92, "intentional chunk ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
