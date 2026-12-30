#ifdef BAD_ABI
#include "cf_touch.h"
_Static_assert(_Generic(&cf_touch, uint32_t (*)(uint8_t *, uint32_t): 1, default: 0),
               "intentional touch ABI mismatch");
#else
#include "../ledger/detectors.c"
#endif
