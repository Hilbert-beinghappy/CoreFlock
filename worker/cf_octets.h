// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_OCTETS_H
#define CF_OCTETS_H
#include <stdint.h>

struct cf_octets { uint8_t a, b, c, d; };

struct cf_octets cf_encode32(uint32_t n);
uint32_t cf_decode32(struct cf_octets v);
#endif
