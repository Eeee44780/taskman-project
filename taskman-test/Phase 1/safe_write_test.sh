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

echo "===== safe_write tests ====="
printf 'old-content\n' > "$DATA_DIR/tasks.txt"
printf 'new-content\n' | safe_write "$DATA_DIR/tasks.txt"
eq "Replace target content" "new-content" "$(cat "$DATA_DIR/tasks.txt")"
# A directory cannot be replaced by mv with a regular file in this usage.
mkdir "$DATA_DIR/target_directory"
printf 'replacement\n' | safe_write "$DATA_DIR/target_directory" >/dev/null 2>&1
result=$?
[ "$result" -ne 0 ] && pass "Return failure when target cannot be replaced" || fail "Return failure when target cannot be replaced"
[ -d "$DATA_DIR/target_directory" ] && pass "Keep original directory on failed write" || fail "Keep original directory on failed write"
summary
