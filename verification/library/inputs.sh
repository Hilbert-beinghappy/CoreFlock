# Explicit core and worker allowlist shared by the native builds.
core=(slot range lease bytes cell use)
workers=(pace mapping touch trial pair hello octets chunk receipt service site admission decimal visit progress window authority lane decision)
suites=(ledger range lease bytes cell use fragment lifetime capacity swap views "${workers[@]}" session record)
sources=()
headers=()
for u in "${core[@]}"; do
    sources+=("src/cf_$u.c")
    headers+=("include/cf_$u.h")
done
for u in "${workers[@]}"; do
    sources+=("worker/cf_$u.c")
    headers+=("worker/cf_$u.h")
done
files=("${sources[@]}" "${headers[@]}" verification/library/{inputs.sh,build.sh,c.sh}
       tests/session/binding.h tests/record/input.h)
for fixture in "${suites[@]}"; do
    files+=("tests/$fixture/replay.c")
    case "$fixture" in
        session|record) files+=("tests/$fixture/expected.txt") ;;
        cell) ;; # Shares the bytes trace.
        *) files+=("tests/$fixture/events.txt" "tests/$fixture/expected.txt") ;;
    esac
done
