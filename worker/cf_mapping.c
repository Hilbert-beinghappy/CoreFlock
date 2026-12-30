// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_mapping.h"
/*@ requires \valid_read(s);
    requires \initialized(s);
    assigns \nothing;
    behavior probe:
      assumes (s->mode == 0 && s->need == 16777216 && s->pid > 0 && s->epoch > 0 && s->base > 0 && s->owner == s->pid && s->observed == s->epoch && s->lo == s->base && s->count == 1 && s->page == 4096 && s->base % 4096 == 0 && s->lo < s->hi && s->hi - s->lo == s->need && s->size == s->need && s->rss == s->need && s->anon == s->need && s->locked == s->need && s->swap == 0 && s->file == 0 && s->shared == 0 && s->ksm == 0 && s->flags == 63);
      ensures \result == 1;
    behavior pool:
      assumes (s->mode == 1 && s->need == 822083584 && s->pid > 0 && s->epoch > 0 && s->base > 0 && s->owner == s->pid && s->observed == s->epoch && s->lo == s->base && s->count == 1 && s->page == 4096 && s->base % 4096 == 0 && s->lo < s->hi && s->hi - s->lo == s->need && s->size == s->need && s->rss == s->need && s->anon == s->need && s->locked == s->need && s->swap == 0 && s->file == 0 && s->shared == 0 && s->ksm == 0 && s->flags == 63);
      ensures \result == 2;
    behavior deny:
      assumes !(s->mode == 0 && s->need == 16777216 && s->pid > 0 && s->epoch > 0 && s->base > 0 && s->owner == s->pid && s->observed == s->epoch && s->lo == s->base && s->count == 1 && s->page == 4096 && s->base % 4096 == 0 && s->lo < s->hi && s->hi - s->lo == s->need && s->size == s->need && s->rss == s->need && s->anon == s->need && s->locked == s->need && s->swap == 0 && s->file == 0 && s->shared == 0 && s->ksm == 0 && s->flags == 63) && !(s->mode == 1 && s->need == 822083584 && s->pid > 0 && s->epoch > 0 && s->base > 0 && s->owner == s->pid && s->observed == s->epoch && s->lo == s->base && s->count == 1 && s->page == 4096 && s->base % 4096 == 0 && s->lo < s->hi && s->hi - s->lo == s->need && s->size == s->need && s->rss == s->need && s->anon == s->need && s->locked == s->need && s->swap == 0 && s->file == 0 && s->shared == 0 && s->ksm == 0 && s->flags == 63);
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_check_mapping(const struct cf_mapping *s)
{
    if (s->pid == 0 || s->epoch == 0 || s->owner != s->pid || s->observed != s->epoch ||
        s->base == 0 || s->page != 4096 || s->base % 4096 != 0 ||
        s->count != 1 || s->lo != s->base || s->hi <= s->lo || s->hi - s->lo != s->need ||
        s->size != s->need || s->rss != s->need || s->anon != s->need ||
        s->locked != s->need || s->swap != 0 || s->file != 0 || s->shared != 0 ||
        s->ksm != 0 || s->flags != 63) {
        return 0;
    }
    if (s->mode == 0 && s->need == 16777216) {
        return 1;
    }
    if (s->mode == 1 && s->need == 822083584) {
        return 2;
    }
    return 0;
}
