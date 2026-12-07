
#!/bin/bash

TEST_ROOT="$(mktemp -d)"
DATA_DIR="$TEST_ROOT/data"

mkdir -p "$DATA_DIR"

passed=0
failed=0

can_complete() {
    local task_id="$1"

    awk -F'|' -v target="$task_id" '
        {
            status[$1]=$5
            deps[$1]=$8
        }

        END {
            if (!(target in status))
                exit 2

            if (deps[target] == "" || deps[target] == "-")
                exit 0

            count=split(deps[target], ids, ",")
            allowed=1

            for (i=1; i<=count; i++) {
                if (status[ids[i]] != "Completed") {
                    printf "Cannot complete: %s (Status: %s)\n",
                        ids[i],
                        (ids[i] in status ? status[ids[i]] : "Missing")
                    allowed=0
                }
            }

            if (allowed)
                exit 0
            exit 1
        }
    ' "$DATA_DIR/tasks.txt"
}

check_result() {
    local description="$1"
    local task_id="$2"
    local expected_status="$3"
    local expected_text="$4"

    local output
    local actual_status

    output=$(can_complete "$task_id" 2>/dev/null)
    actual_status=$?

    if [ "$actual_status" -eq "$expected_status" ] &&
       [ "$output" = "$expected_text" ]; then
        echo "PASS: $description"
        ((passed++))
    else
        echo "FAIL: $description"
        echo "Expected exit status: $expected_status"
        echo "Actual exit status: $actual_status"
        echo "Expected output: [$expected_text]"
        echo "Actual output: [$output]"
        ((failed++))
    fi
}

echo "TEST 1: All dependencies completed"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|Completed|2026-12-10|Lab|-|none|2026-12-01|2026-12-05
T002|P001|Task Two|High|Pending|2026-12-15|Lab|T001|none|2026-12-01|-
EOF

check_result "Completed dependency allows completion" \
    "T002" 0 ""

echo
echo "TEST 2: No dependencies"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|Pending|2026-12-10|Lab|-|none|2026-12-01|-
EOF

check_result "Task without dependencies is allowed" \
    "T001" 0 ""

echo
echo "TEST 3: Pending dependency"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|Pending|2026-12-10|Lab|-|none|2026-12-01|-
T002|P001|Task Two|High|Pending|2026-12-15|Lab|T001|none|2026-12-01|-
EOF

check_result "Pending dependency blocks completion" \
    "T002" 1 \
    "Cannot complete: T001 (Status: Pending)"

echo
echo "TEST 4: In-Progress dependency"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|In-Progress|2026-12-10|Lab|-|none|2026-12-01|-
T002|P001|Task Two|High|Pending|2026-12-15|Lab|T001|none|2026-12-01|-
EOF

check_result "In-Progress dependency blocks completion" \
    "T002" 1 \
    "Cannot complete: T001 (Status: In-Progress)"

echo
echo "TEST 5: Multiple unfinished dependencies"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|Pending|2026-12-10|Lab|-|none|2026-12-01|-
T002|P001|Task Two|High|In-Progress|2026-12-11|Lab|-|none|2026-12-01|-
T003|P001|Task Three|High|Completed|2026-12-12|Lab|-|none|2026-12-01|2026-12-05
T004|P001|Task Four|High|Pending|2026-12-15|Lab|T001,T002,T003|none|2026-12-01|-
EOF

check_result "All unfinished dependencies are displayed" \
    "T004" 1 \
    $'Cannot complete: T001 (Status: Pending)\nCannot complete: T002 (Status: In-Progress)'

echo
echo "TEST 6: Missing dependency"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T002|P001|Task Two|High|Pending|2026-12-15|Lab|T999|none|2026-12-01|-
EOF

check_result "Missing dependency is reported" \
    "T002" 1 \
    "Cannot complete: T999 (Status: Missing)"

echo
echo "TEST 7: Missing target task"

check_result "Non-existing target returns missing" \
    "T999" 2 ""

echo
echo "TEST 8: Empty tasks file"

: > "$DATA_DIR/tasks.txt"

check_result "Empty file returns missing" \
    "T001" 2 ""

echo
echo "TEST 9: Already completed task"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|Completed|2026-12-10|Lab|-|none|2026-12-01|2026-12-05
T002|P001|Task Two|High|Completed|2026-12-15|Lab|T001|none|2026-12-01|2026-12-05
EOF

check_result "Completed task with completed dependencies is allowed" \
    "T002" 0 ""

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
