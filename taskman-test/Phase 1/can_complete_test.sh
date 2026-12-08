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
echo "===== can_complete tests ====="
cat > "$DATA_DIR/tasks.txt" <<'DATA'
T001|P001|Prepare|High|Completed|2026-12-01|Study|-|none|2026-11-20|2026-12-01
T002|P001|Build|Medium|Pending|2026-12-10|Study|T001|none|2026-11-21|-
T003|P001|Test|Low|Pending|2026-12-11|Study|T002|none|2026-11-22|-
T004|P001|Blocked by missing|Low|Pending|2026-12-12|Study|T999|none|2026-11-23|-
DATA
status "T002 can complete because T001 is completed" 0 can_complete T002
status "T003 cannot complete while T002 is pending" 1 can_complete T003
status "Missing dependency prevents completing T004" 1 can_complete T004
status "Unknown task returns exit 2" 2 can_complete T999
summary
