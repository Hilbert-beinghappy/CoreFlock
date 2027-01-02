#!/bin/bash
set -euo pipefail
export LC_ALL=C
ulimit -c 0
out=duplex
mkdir "$out"
tool=/work/cbmc-6.11.0-a01/cbmc
echo "a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995  $tool" | sha256sum --strict -c -
base=(timeout -k 3s 120s "$tool" --c17 --arch x86_64 --os linux --LP64 --gcc --mm sc --unwind 17
      -I worker -I tests/duplex worker/cf_{pair,hello,octets,service,pace,lane,window,authority,decision,chunk,receipt}.c verification/duplex/bounded.c
      --function check_duplex)
"${base[@]}" --all-properties --trace --unwinding-assertions --bounds-check --pointer-check \
    --pointer-primitive-check --pointer-overflow-check --signed-overflow-check \
    --unsigned-overflow-check --conversion-check --memory-leak-check --memory-cleanup-check > "$out/check" 2>&1 ||
    { tail -60 "$out/check"; exit 1; }
grep -Fx 'VERIFICATION SUCCESSFUL' "$out/check"
tail -5 "$out/check"
grep -E '^\*\* 0 of 734 failed' "$out/check"
for name in exact replay swap idle range budget deadline elapsed charged retry latched width adjacent span key verified progress flow_range flow_unique both stream_window phase owner renew withdraw tickets supervisor wait_valid wait_exact wait_latched peak_growth peak_held peak_closed balance total surplus formal_send formal_close formal_commit formal_latch formal_closed formal_retry alarm_bound original calibration direct relay path_range path_sticky metadata delivery once same_object held_balance slot_ok slot_fault slot_reject page_range page_split current_version old_version version_bound replayed no_receipt ambiguous cut_offset cut_reject cut_progress cut_high cut_distinct before prepared abort_stop lookup release no_repeat stale promise_cut publish_cut no_release sequence_bound sequence_guard sequence_next pool_range pool_unique pool_span pool_exact pool_progress sparse sparse_end sparse_stop lock_range lock_unique lock_fit matched_range matched_invalid matched_block matched_unique cal_progress cal_terminal cal_stop cal_alarm native_shape native_window native_request burst_bound burst_progress frame_exact space_control space_gap space_closed digest_extent digest_unique route_range route_extent route_return half_range half_unique credit_range credit_unique credit_size credit_tick even_extent even_gap window_permit window_stop formal_fit formal_work formal_stall fault_range fault_unique audit_step audit_sum audit_replay audit_mirror pick_valid pick_target read_commit read_once read_window read_tag loss_capacity loss_extent loss_sealed grain_valid grain_step grain_frozen grain_pressure grain_down grain_up grain_history page_swap page_drained page_epoch page_value page_unchanged page_once fixture_mate fixture_range fixture_physical backing_bound backing_complete page_flags page_scan page_offset withdraw_range withdraw_version integrity_delivery integrity_repair integrity_directory view_extent view_frozen scrub_due trace_extent trace_cross trace_mix trace_piece trace_tail trace_ticket local_threshold host_command host_return; do
    grep -F " duplex.$name: SUCCESS" "$out/check"
done
"${base[@]}" -DWITNESSES --cover cover --show-test-suite > "$out/cover" 2>&1
grep -E '^\*\* 129 of 129 covered ' "$out/cover"
sha256sum "$out"/{check,cover}
bash verification/duplex/build.sh
bash verification/runtime.sh duplex 2>&1 | tee duplex/runtime.log
test "$(grep -c '^E05 .* PASS ' duplex/runtime.log)" = 4
grep -Fxq 'COMPLETE runtime duplex' duplex/runtime.log
echo 'COMPLETE C duplex'
