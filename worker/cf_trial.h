// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TRIAL_H
#define CF_TRIAL_H
#include <stdint.h>

/* Next action after a completed call. Any nonzero status reports failure or
 * cancellation. End (0) never erases errors, which belong to the caller. */
enum cf_trial_action {
    CF_END = 0, CF_MAP, CF_PROTECT, CF_TOUCH, CF_LOCK, CF_SAMPLE, CF_UNLOCK, CF_UNMAP
};

uint32_t cf_trial(uint32_t a, uint32_t f, uint32_t c);
#endif
