// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_octets.h"
/*@ assigns \nothing;
    ensures \result.a == n / 16777216;
    ensures \result.b == (n / 65536) % 256;
    ensures \result.c == (n / 256) % 256;
    ensures \result.d == n % 256;
*/
struct cf_octets cf_encode32(uint32_t n)
{
    return (struct cf_octets){
        (uint8_t)(n / 16777216u),
        (uint8_t)((n / 65536u) % 256u),
        (uint8_t)((n / 256u) % 256u),
        (uint8_t)(n % 256u)
    };
}

/*@ assigns \nothing;
    ensures \result == v.a * 16777216 + v.b * 65536 + v.c * 256 + v.d;
*/
uint32_t cf_decode32(struct cf_octets v)
{
    return v.a * 16777216u + v.b * 65536u + v.c * 256u + v.d;
}
