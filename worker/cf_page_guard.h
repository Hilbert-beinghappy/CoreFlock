// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_PAGE_GUARD_H
#define CF_PAGE_GUARD_H
#include "cf_admission.h"

/* Resolve permissions at the owner before obtaining any page bytes. */
static inline uint32_t cf_remote_page_width(struct cf_admission v)
{
    return v.origin != v.target && v.bytes == 4096 && cf_admit(v) == 1 ? 4096u : 0u;
}
#endif
