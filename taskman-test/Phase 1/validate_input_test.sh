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

echo "===== validate_input tests ====="
REF_DATE="2026-12-08"
eq "Accept and normalize priority" "High" "$(validate_input priority <<< "high")"
eq "Accept and normalize status" "In-Progress" "$(validate_input status <<< "in-progress")"
eq "Accept recurrence case-insensitively" "monthly" "$(validate_input recurrence <<< "MONTHLY")"
eq "Accept title with spaces" "A valid task title" "$(validate_input title <<< "A valid task title")"
eq "Accept due date not before reference date" "2026-12-09" "$(validate_input due_date <<< "2026-12-09")"
printf 'P001|Project One|Owner|2026-12-01|Active\n' > "$DATA_DIR/projects.txt"
eq "Accept existing active project ID" "P001" "$(validate_input project_id <<< "P001")"
printf 'T001|P001|Task one|High|Pending|2026-12-10|Study|-|none|2026-12-01|-\n' > "$DATA_DIR/tasks.txt"
eq "Accept existing dependency ID" "T001" "$(validate_input dependencies <<< "T001")"
eq "Accept no dependencies marker" "-" "$(validate_input dependencies <<< "-")"
summary
