// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_pace.h"
/*@ requires \valid(s);
    requires \initialized(s);
    assigns s->ctrl, s->data;
    behavior terminal:
      assumes (stop != 0 || tick >= 7200000 || s->ctrl > 7200000 || s->data > 7200000);
      assigns s->ctrl, s->data;
      ensures \result == 2 && s->ctrl == 7200001 && s->data == 7200001;
    behavior control:
      assumes !(stop != 0 || tick >= 7200000 || s->ctrl > 7200000 || s->data > 7200000) && (lane == 0 && 0 < bytes && bytes <= 1024 && s->ctrl <= tick);
      assigns s->ctrl;
      ensures \result == 1 && s->ctrl == tick + 1 && s->data == \old(s->data);
    behavior payload:
      assumes !(stop != 0 || tick >= 7200000 || s->ctrl > 7200000 || s->data > 7200000) && (lane == 1 && 0 < bytes && bytes <= 16384 && s->data <= tick);
      assigns s->data;
      ensures \result == 1 && s->data == tick + 1 && s->ctrl == \old(s->ctrl);
    behavior deny:
      assumes !(stop != 0 || tick >= 7200000 || s->ctrl > 7200000 || s->data > 7200000) && !(lane == 0 && 0 < bytes && bytes <= 1024 && s->ctrl <= tick) && !(lane == 1 && 0 < bytes && bytes <= 16384 && s->data <= tick);
      assigns \nothing;
      ensures \result == 0 && s->ctrl == \old(s->ctrl) && s->data == \old(s->data);
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_permit(struct cf_pace *s, uint32_t tick, uint32_t lane,
                   uint32_t bytes, uint32_t stop)
{
    if (stop != 0 || tick >= 7200000u || s->ctrl > 7200000u || s->data > 7200000u) {
        s->ctrl = 7200001u;
        s->data = 7200001u;
        return 2;
    }
    if (lane == 0 && bytes > 0 && bytes <= 1024u && tick >= s->ctrl) {
        s->ctrl = tick + 1u;
        return 1;
    }
    if (lane == 1 && bytes > 0 && bytes <= 16384u && tick >= s->data) {
        s->data = tick + 1u;
        return 1;
    }
    return 0;
}
