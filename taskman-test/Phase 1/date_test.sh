is_valid_date() {
    local date_value="$1"
    [[ "$date_value" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    [ "$(date -d "$date_value" +%F 2>/dev/null)" = "$date_value" ]
}

test_date() {
    if is_valid_date "$1"; then
        echo "PASS: $1 is valid"
    else
        echo "REJECTED: $1 is invalid"
    fi
}

test_date "2026-12-07"
test_date "2024-02-29"
test_date "2025-02-29"
test_date "2026-02-30"
test_date "2026-13-07"
test_date "2026-00-07"
test_date "2026-12-00"
test_date "2026-04-31"
test_date "2026-01-31"
test_date "07-12-2026"
test_date "2026-2-7"
test_date ""
test_date "abcd-ef-gh"
test_date "2026/12/07"
test_date "2026-12-07abc"
