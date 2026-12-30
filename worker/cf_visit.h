// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_VISIT_H
#define CF_VISIT_H
#include <stdint.h>

/* Global block number or UINT32_MAX. Side 0 is local, 1 is remote. */
uint32_t cf_visit(uint32_t n, uint32_t pass, uint32_t side, uint32_t i);
#endif
