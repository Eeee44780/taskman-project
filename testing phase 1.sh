#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TASKMAN_FILE="$SCRIPT_DIR/taskman.sh"

passed=0
failed=0

check_result() {
    local description="$1"
    local expected="$2"
    local actual="$3"

    if [ "$expected" = "$actual" ]; then
        echo "PASS: $description"
        ((passed++))
    else
        echo "FAIL: $description | Expected: $expected | Actual: $actual"
        ((failed++))
    fi
}

is_valid_date() {
    local date_value="$1"
    [[ "$date_value" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    [ "$(date -d "$date_value" +%F 2>/dev/null)" = "$date_value" ]
}

get_reference_date() {
    local candidate

    if [ -n "$OPT_DATE" ]; then
        candidate="$OPT_DATE"
    elif [ -n "$TODAY" ]; then
        candidate="$TODAY"
    else
        candidate="$(date +%F)"
    fi

    if ! is_valid_date "$candidate"; then
        echo "Error: invalid reference date '$candidate'" >&2
        exit 2
    fi

    REF_DATE="$candidate"
}


echo "TESTING PHASE 1"
echo
echo "TEST 1: Bash Syntax"

if bash -n "$TASKMAN_FILE"; then
    echo "PASS: taskman.sh syntax is valid"
    ((passed++))
else
    echo "FAIL: taskman.sh contains syntax errors"
    ((failed++))
fi

echo
echo "TEST 2: is_valid_date()"

test_date() {
    local input="$1"
    local expected="$2"

    if is_valid_date "$input"; then
        actual="valid"
    else
        actual="invalid"
    fi

    check_result "Date: '$input'" "$expected" "$actual"
}

test_date "2026-12-07" "valid"
test_date "2024-02-29" "valid"
test_date "2025-02-29" "invalid"
test_date "2026-02-30" "invalid"
test_date "2026-13-07" "invalid"
test_date "2026-00-07" "invalid"
test_date "2026-12-00" "invalid"
test_date "2026-04-31" "invalid"
test_date "2026-01-31" "valid"
test_date "07-12-2026" "invalid"
test_date "2026-2-7" "invalid"
test_date "" "invalid"
test_date "abcd-ef-gh" "invalid"
test_date "2026/12/07" "invalid"
test_date "2026-12-07abc" "invalid"

echo
echo "TEST 3: get_reference_date()"

test_reference_valid() {
    local description="$1"
    local expected="$2"

    if get_reference_date && [ "$REF_DATE" = "$expected" ]; then
        check_result "$description" "$expected" "$REF_DATE"
    else
        check_result "$description" "$expected" "wrong result"
    fi
}

test_reference_invalid() {
    local description="$1"

    (get_reference_date) 2>/dev/null
    local actual_status=$?

    check_result "$description" "2" "$actual_status"
}

OPT_DATE="2026-12-10"
TODAY="2026-12-08"
test_reference_valid "OPT_DATE has priority" "2026-12-10"

OPT_DATE=""
TODAY="2026-12-08"
test_reference_valid "TODAY fallback" "2026-12-08"

OPT_DATE=""
TODAY=""
test_reference_valid "System date fallback" "$(date +%F)"

OPT_DATE="2026-13-10"
TODAY="2026-12-08"
test_reference_invalid "Invalid OPT_DATE is rejected"

OPT_DATE="2026-12-10"
TODAY="2026-13-08"
test_reference_valid "Valid OPT_DATE overrides invalid TODAY" "2026-12-10"

OPT_DATE=""
TODAY="2026-02-30"
test_reference_invalid "Invalid TODAY is rejected"

OPT_DATE=""
TODAY=""
test_reference_valid "Both empty use system date" "$(date +%F)"

echo "TEST SUMMARY"
echo "Passed: $passed"
echo "Failed: $failed"
echo "Total: $((passed + failed))"
if [ "$failed" -gt 0 ]; then
    exit 1
fi
