#!/bin/bash
set -u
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

echo "===== is_valid_date tests ====="
status "Accept valid date" 0 is_valid_date "2026-12-08"
status "Reject impossible date" 1 is_valid_date "2026-02-30"
status "Reject wrong format" 1 is_valid_date "08-12-2026"
status "Reject empty date" 1 is_valid_date ""
summary
