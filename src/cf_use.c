// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_use.h"

/*@ assigns \nothing;
    ensures \result == 0 || \result == 1 || \result == 6 || \result == 7;
    ensures (\result == 0) <==>
        !(((s.phase == 2) || (s.phase == 3)) && ((slot < 2) && ((0 < owner) && ((0 < revision) && ((e.slot == slot) && ((e.owner == owner) && ((e.gen == s.gen) && (e.revision == revision))))))));
    ensures (\result == 1) <==>
        ((((s.phase == 2) || (s.phase == 3)) && ((slot < 2) && ((0 < owner) && ((0 < revision) && ((e.slot == slot) && ((e.owner == owner) && ((e.gen == s.gen) && (e.revision == revision)))))))) && (((e.used == s.used) && ((e.grant <= 1) && (e.holder <= 2))) && ((e.grant == 1) && ((e.holder == 1) && (now < e.until)))));
    ensures (\result == 6) <==>
        ((((s.phase == 2) || (s.phase == 3)) && ((slot < 2) && ((0 < owner) && ((0 < revision) && ((e.slot == slot) && ((e.owner == owner) && ((e.gen == s.gen) && (e.revision == revision)))))))) && (((e.used == s.used) && ((e.grant <= 1) && (e.holder <= 2))) && !((e.grant == 1) && ((e.holder == 1) && (now < e.until)))));
    ensures (\result == 7) <==>
        ((((s.phase == 2) || (s.phase == 3)) && ((slot < 2) && ((0 < owner) && ((0 < revision) && ((e.slot == slot) && ((e.owner == owner) && ((e.gen == s.gen) && (e.revision == revision)))))))) && !((e.used == s.used) && ((e.grant <= 1) && (e.holder <= 2))));
*/
uint32_t cf_use(struct cf_slot s, uint32_t slot, uint32_t owner,
                uint32_t revision, uint32_t now, struct cf_evidence e)
{
    if ((s.phase != CF_LIVE && s.phase != CF_BUSY) || slot >= 2 ||
        owner == 0 || revision == 0 || e.slot != slot || e.owner != owner ||
        e.gen != s.gen || e.revision != revision) return CF_REJECT_EVIDENCE;
    if (e.used != s.used || e.grant > 1 || e.holder > 2) return CF_UNKNOWN_USE;
    if (e.grant == 1 && e.holder == 1 && now < e.until) return CF_KEEP;
    return CF_END_USE;
}
