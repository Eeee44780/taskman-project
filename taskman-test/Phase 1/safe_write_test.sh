
#!/bin/bash

TEST_ROOT="$(mktemp -d)"
passed=0
failed=0

safe_write() {
    local target_file="$1"
    local temp_file

    temp_file=$(mktemp "$DATA_DIR/.tmp.XXXXXX") || return 1

    if ! cat > "$temp_file"; then
        rm -f "$temp_file"
        return 1
    fi

    if ! mv -f -- "$temp_file" "$target_file"; then
        rm -f "$temp_file"
        return 1
    fi

    return 0
}

check_result() {
    local description="$1"
    local result="$2"

    if [ "$result" -eq 0 ]; then
        echo "PASS: $description"
        ((passed++))
    else
        echo "FAIL: $description"
        ((failed++))
    fi
}

has_no_temp_files() {
    ! find "$DATA_DIR" -maxdepth 1 -name '.tmp.*' | grep -q .
}

echo "TEST 1: Write a new file"

DATA_DIR="$TEST_ROOT/test1"
mkdir -p "$DATA_DIR"
safe_write "$DATA_DIR/tasks.txt" <<< "Task One"
result=1
[ "$(cat "$DATA_DIR/tasks.txt")" = "Task One" ] && result=0
check_result "New file created with correct content" "$result"

echo
echo "TEST 2: Replace existing file"

DATA_DIR="$TEST_ROOT/test2"
mkdir -p "$DATA_DIR"
echo "Old Data" > "$DATA_DIR/tasks.txt"
safe_write "$DATA_DIR/tasks.txt" <<< "New Data"
result=1
[ "$(cat "$DATA_DIR/tasks.txt")" = "New Data" ] && result=0
check_result "Existing content replaced successfully" "$result"

echo
echo "TEST 3: Write an empty file"

DATA_DIR="$TEST_ROOT/test3"
mkdir -p "$DATA_DIR"
safe_write "$DATA_DIR/tasks.txt" </dev/null
result=1
[ -f "$DATA_DIR/tasks.txt" ] && [ ! -s "$DATA_DIR/tasks.txt" ] && result=0
check_result "Empty file written successfully" "$result"

echo
echo "TEST 4: Create file when target does not exist"

DATA_DIR="$TEST_ROOT/test4"
mkdir -p "$DATA_DIR"
safe_write "$DATA_DIR/new.txt" <<< "New File"
result=1
[ -f "$DATA_DIR/new.txt" ] && result=0
check_result "Missing target file created" "$result"

echo
echo "TEST 5: mktemp failure"

DATA_DIR="$TEST_ROOT/test5"
mkdir -p "$DATA_DIR"
echo "Original Data" > "$DATA_DIR/tasks.txt"

mktemp() {
    return 1
}

safe_write "$DATA_DIR/tasks.txt" <<< "New Data"
status=$?
unset -f mktemp

result=1
[ "$status" -ne 0 ] && [ "$(cat "$DATA_DIR/tasks.txt")" = "Original Data" ] && result=0
check_result "Original data preserved when mktemp fails" "$result"

echo
echo "TEST 6: cat failure"

DATA_DIR="$TEST_ROOT/test6"
mkdir -p "$DATA_DIR"
echo "Original Data" > "$DATA_DIR/tasks.txt"

cat() {
    return 1
}

safe_write "$DATA_DIR/tasks.txt" <<< "New Data"
status=$?
unset -f cat

result=1
[ "$status" -ne 0 ] && [ "$(cat "$DATA_DIR/tasks.txt")" = "Original Data" ] && has_no_temp_files && result=0
check_result "Original data preserved when writing fails" "$result"

echo
echo "TEST 7: mv failure"

DATA_DIR="$TEST_ROOT/test7"
mkdir -p "$DATA_DIR"
echo "Original Data" > "$DATA_DIR/tasks.txt"

mv() {
    return 1
}

safe_write "$DATA_DIR/tasks.txt" <<< "New Data"
status=$?
unset -f mv

result=1
[ "$status" -ne 0 ] && [ "$(cat "$DATA_DIR/tasks.txt")" = "Original Data" ] && has_no_temp_files && result=0
check_result "Original data preserved when mv fails" "$result"

echo
echo "TEST 8: Temporary file location"

DATA_DIR="$TEST_ROOT/test8"
mkdir -p "$DATA_DIR"
mv_location_ok=0

mv() {
    case "$3" in
        "$DATA_DIR"/.tmp.*) mv_location_ok=1 ;;
    esac
    command mv "$@"
}

safe_write "$DATA_DIR/tasks.txt" <<< "Test Data"
status=$?
unset -f mv

result=1
[ "$status" -eq 0 ] && [ "$mv_location_ok" -eq 1 ] && result=0
check_result "Temporary file created inside DATA_DIR" "$result"

echo
echo "TEST 9: No temporary files left after success"

result=1
has_no_temp_files && result=0
check_result "No temporary files remain" "$result"

echo
echo "=============================="
echo "TEST SUMMARY"
echo "=============================="
echo "Passed: $passed"
echo "Failed: $failed"
echo "Total: $((passed + failed))"

rm -rf "$TEST_ROOT"

if [ "$failed" -gt 0 ]; then
    exit 1
fi

