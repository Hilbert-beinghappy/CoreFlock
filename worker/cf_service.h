// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_SERVICE_H
#define CF_SERVICE_H
#include <stdint.h>

/* Sole writer. Phase zero is terminal. Evidence is a local decision. */
enum cf_service_phase { CF_STOPPED, CF_BINDING, CF_IDLE, CF_RECEIVING, CF_PREPARED, CF_SETTLING };
enum cf_service_event { CF_BOUND = 1, CF_REQUEST_RESERVED, CF_VERIFIED, CF_COMMITTED, CF_SETTLED };
struct cf_service {
    uint32_t phase, event, ref, observed;
    uint32_t control, data, live, evidence;
};
uint32_t cf_service_step(struct cf_service v);
#endif
