#ifdef BAD_ABI
#include "cf_progress.h"
_Static_assert(sizeof(struct cf_progress_record) == 36, "intentional progress ABI mismatch");
#elif defined(BAD_THREAD)
#include "../../verification/race/control.c"
#else
#include "../ledger/detectors.c"
#endif
