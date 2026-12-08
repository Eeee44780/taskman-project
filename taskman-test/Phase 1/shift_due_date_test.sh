#!/bin/bash
set -u
TODAY=""
SOURCE_FILE="${1:-./taskman.sh}"
[ -f "$SOURCE_FILE" ] || { echo "ERROR: taskman.sh not found: $SOURCE_FILE" >&2; exit 1; }
TEST_ROOT=$(mktemp -d) || exit 1
trap 'rm -rf "$TEST_ROOT"' EXIT
cp "$SOURCE_FILE" "$TEST_ROOT/taskman.sh" || exit 1
cd "$TEST_ROOT" || exit 1
source ./taskman.sh <<< "0" >/dev/null
PASS=0
FAIL=0
pass() { echo "PASS: $1"; PASS=$((PASS+1)); }
fail() { echo "FAIL: $1"; FAIL=$((FAIL+1)); }
eq() {
    local name="$1" expected="$2" actual="$3"
    if [ "$expected" = "$actual" ]; then pass "$name"; else fail "$name (expected [$expected], got [$actual])"; fi
}
status() {
    local name="$1" expected="$2"
    shift 2
    "$@" >/dev/null 2>&1
    local actual=$?
    if [ "$actual" -eq "$expected" ]; then pass "$name"; else fail "$name (expected exit $expected, got $actual)"; fi
}
summary() {
    echo "Passed: $PASS"
    echo "Failed: $FAIL"
    [ "$FAIL" -eq 0 ]
}
mkdir -p "$DATA_DIR"
: > "$DATA_DIR/projects.txt"
: > "$DATA_DIR/tasks.txt"
: > "$DATA_DIR/activity.log"
: > "$DATA_DIR/notifications.log"
: > "$DATA_DIR/counters.txt"

echo "===== shift_due_date tests ====="
eq "Daily recurrence" "2026-02-01" "$(shift_due_date 2026-01-31 daily)"
eq "Weekly recurrence" "2026-02-07" "$(shift_due_date 2026-01-31 weekly)"
eq "Monthly day 31 adjusts to February end" "2026-02-28" "$(shift_due_date 2026-01-31 monthly)"
eq "Monthly leap-year adjustment" "2024-02-29" "$(shift_due_date 2024-01-31 monthly)"
eq "Monthly day 30 adjusts to February end" "2026-02-28" "$(shift_due_date 2026-01-30 monthly)"
eq "None keeps same date" "2026-01-31" "$(shift_due_date 2026-01-31 none)"
status "Reject invalid recurrence" 1 shift_due_date 2026-01-31 yearly
status "Reject invalid date" 1 shift_due_date 2026-02-30 monthly
summary
