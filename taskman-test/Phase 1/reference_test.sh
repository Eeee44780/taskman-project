
#!/bin/bash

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

test_valid() {
    local description="$1"
    local expected="$2"

    if get_reference_date && [ "$REF_DATE" = "$expected" ]; then
        echo "PASS: $description -> $REF_DATE"
    else
        echo "FAIL: $description"
    fi
}

test_invalid() {
    local description="$1"
    local actual_status

    (get_reference_date) 2>/dev/null
    actual_status=$?

    if [ "$actual_status" -eq 2 ]; then
        echo "PASS: $description -> rejected with exit 2"
    else
        echo "FAIL: $description -> exit $actual_status"
    fi
}

echo "Test 1: OPT_DATE has priority"
OPT_DATE="2026-12-10"
TODAY="2026-12-08"
test_valid "OPT_DATE priority" "2026-12-10"

echo "Test 2: TODAY is used when OPT_DATE is empty"
OPT_DATE=""
TODAY="2026-12-08"
test_valid "TODAY fallback" "2026-12-08"

echo "Test 3: System date is used when both are empty"
OPT_DATE=""
TODAY=""
test_valid "System date fallback" "$(date +%F)"

echo "Test 4: Invalid OPT_DATE must be rejected"
OPT_DATE="2026-13-10"
TODAY="2026-12-08"
test_invalid "Invalid OPT_DATE"

echo "Test 5: Valid OPT_DATE works even if TODAY is invalid"
OPT_DATE="2026-12-10"
TODAY="2026-13-08"
test_valid "Valid OPT_DATE overrides invalid TODAY" "2026-12-10"

echo "Test 6: Invalid TODAY must be rejected"
OPT_DATE=""
TODAY="2026-02-30"
test_invalid "Invalid TODAY"

echo "Test 7: Both values empty"
OPT_DATE=""
TODAY=""
test_valid "Both empty" "$(date +%F)"
