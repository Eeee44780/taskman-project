
#!/bin/bash

passed=0
failed=0

TEST_ROOT="$(mktemp -d)"

init_data_dir() {
    mkdir -p "$DATA_DIR" || return 1
    local file
    for file in projects.txt tasks.txt activity.log notifications.log counters.txt; do
        [ -f "$DATA_DIR/$file" ] || : > "$DATA_DIR/$file" || return 1
    done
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

echo "TEST 1: Create missing data directory"

DATA_DIR="$TEST_ROOT/test1/data"

if init_data_dir; then
    check_result "Data directory created" 0
else
    check_result "Data directory created" 1
fi

echo
echo "TEST 2: Create all missing files"

DATA_DIR="$TEST_ROOT/test2/data"
mkdir -p "$DATA_DIR"

if init_data_dir; then
    files_ok=0
    for file in projects.txt tasks.txt activity.log notifications.log counters.txt; do
        [ -f "$DATA_DIR/$file" ] || files_ok=1
    done
    check_result "All five files created" "$files_ok"
else
    check_result "All five files created" 1
fi

echo
echo "TEST 3: Preserve existing files"

DATA_DIR="$TEST_ROOT/test3/data"
mkdir -p "$DATA_DIR"
printf 'P001|Project One|Sara|2026-12-07|Active\n' > "$DATA_DIR/projects.txt"
printf 'T001|P001|Task One|High|Pending|2026-12-10|Lab|-|none|2026-12-07|-\n' > "$DATA_DIR/tasks.txt"

init_data_dir
result=0

grep -q 'P001|Project One' "$DATA_DIR/projects.txt" || result=1
grep -q 'T001|P001|Task One' "$DATA_DIR/tasks.txt" || result=1

check_result "Existing file contents preserved" "$result"

echo
echo "TEST 4: Create only missing files"

DATA_DIR="$TEST_ROOT/test4/data"
mkdir -p "$DATA_DIR"
printf 'Existing project data\n' > "$DATA_DIR/projects.txt"

if init_data_dir; then
    result=0
    [ "$(cat "$DATA_DIR/projects.txt")" = "Existing project data" ] || result=1

    for file in tasks.txt activity.log notifications.log counters.txt; do
        [ -f "$DATA_DIR/$file" ] || result=1
    done

    check_result "Missing files created without changing existing file" "$result"
else
    check_result "Missing files created without changing existing file" 1
fi

echo
echo "TEST 5: Run initialization twice"

DATA_DIR="$TEST_ROOT/test5/data"
init_data_dir
printf 'Keep this data\n' > "$DATA_DIR/tasks.txt"
init_data_dir
result=0

[ "$(cat "$DATA_DIR/tasks.txt")" = "Keep this data" ] || result=1
check_result "Second initialization preserves data" "$result"

echo
echo "TEST 6: All files already exist"

DATA_DIR="$TEST_ROOT/test6/data"
mkdir -p "$DATA_DIR"

for file in projects.txt tasks.txt activity.log notifications.log counters.txt; do
    printf 'Original content\n' > "$DATA_DIR/$file"
done

init_data_dir
result=0

for file in projects.txt tasks.txt activity.log notifications.log counters.txt; do
    [ "$(cat "$DATA_DIR/$file")" = "Original content" ] || result=1
done

check_result "All existing files preserved" "$result"

echo
echo "TEST 7: Invalid data directory path"

printf 'Not a directory\n' > "$TEST_ROOT/not_directory"
DATA_DIR="$TEST_ROOT/not_directory/data"

if init_data_dir 2>/dev/null; then
    check_result "Invalid directory path rejected" 1
else
    check_result "Invalid directory path rejected" 0
fi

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
