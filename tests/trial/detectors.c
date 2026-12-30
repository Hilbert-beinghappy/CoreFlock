#ifdef BAD_ABI
#include "cf_trial.h"
_Static_assert(CF_UNLOCK == 7, "intentional trial ABI mismatch");
#else
#include "../ledger/detectors.c"
#endif
