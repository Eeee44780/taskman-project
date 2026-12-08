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

echo "===== log_activity tests ====="
: > "$DATA_DIR/activity.log"
status "Append activity entry" 0 log_activity ADD_TASK T001 "Task added"
grep -q 'ADD_TASK T001 - Task added' "$DATA_DIR/activity.log" && pass "Write action, ID, and details" || fail "Write action, ID, and details"
line_count=$(wc -l < "$DATA_DIR/activity.log")
eq "Append one line" "1" "$line_count"
summary
