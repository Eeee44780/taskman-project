
#!/bin/bash

TEST_ROOT="$(mktemp -d)"
DATA_DIR="$TEST_ROOT/data"

mkdir -p "$DATA_DIR"

passed=0
failed=0

is_blocked() {
    local task_id="$1"

    awk -F'|' -v target="$task_id" '
        {
            status[$1]=$5
            deps[$1]=$8
        }
        END {
            if (!(target in status))
                exit 2

            if (status[target] == "Completed" ||
                deps[target] == "" ||
                deps[target] == "-")
                exit 1

            count=split(deps[target], ids, ",")
            blocked=0

            for (i=1; i<=count; i++) {
                if (!(ids[i] in status) || status[ids[i]] != "Completed") {
                    printf "Blocking task: %s (Status: %s)\n",
                        ids[i],
                        (ids[i] in status ? status[ids[i]] : "Missing")
                    blocked=1
                }
            }

            if (blocked)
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

    output=$(is_blocked "$task_id" 2>/dev/null)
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

echo "TEST 1: Missing task"

: > "$DATA_DIR/tasks.txt"

check_result \
    "Non-existing task returns missing" \
    "T999" 2 ""

echo
echo "TEST 2: Completed task"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|Completed|2026-12-10|Lab|-|none|2026-12-01|2026-12-05
EOF

check_result \
    "Completed task is not blocked" \
    "T001" 1 ""

echo
echo "TEST 3: Task without dependencies"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|Pending|2026-12-10|Lab|-|none|2026-12-01|-
EOF

check_result \
    "Task without dependencies is not blocked" \
    "T001" 1 ""

echo
echo "TEST 4: All dependencies completed"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|Completed|2026-12-10|Lab|-|none|2026-12-01|2026-12-05
T002|P001|Task Two|High|Completed|2026-12-10|Lab|-|none|2026-12-01|2026-12-05
T003|P001|Task Three|High|Pending|2026-12-15|Lab|T001,T002|none|2026-12-01|-
EOF

check_result \
    "All completed dependencies allow the task" \
    "T003" 1 ""

echo
echo "TEST 5: Pending dependency"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|Pending|2026-12-10|Lab|-|none|2026-12-01|-
T002|P001|Task Two|High|Pending|2026-12-15|Lab|T001|none|2026-12-01|-
EOF

check_result \
    "Pending dependency blocks the task" \
    "T002" 0 \
    "Blocking task: T001 (Status: Pending)"

echo
echo "TEST 6: In-Progress dependency"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|In-Progress|2026-12-10|Lab|-|none|2026-12-01|-
T002|P001|Task Two|High|Pending|2026-12-15|Lab|T001|none|2026-12-01|-
EOF

check_result \
    "In-Progress dependency blocks the task" \
    "T002" 0 \
    "Blocking task: T001 (Status: In-Progress)"

echo
echo "TEST 7: Multiple unfinished dependencies"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T001|P001|Task One|High|Pending|2026-12-10|Lab|-|none|2026-12-01|-
T002|P001|Task Two|High|In-Progress|2026-12-11|Lab|-|none|2026-12-01|-
T003|P001|Task Three|High|Completed|2026-12-12|Lab|-|none|2026-12-01|2026-12-05
T004|P001|Task Four|High|Pending|2026-12-15|Lab|T001,T002,T003|none|2026-12-01|-
EOF

check_result \
    "All unfinished dependencies are displayed" \
    "T004" 0 \
    $'Blocking task: T001 (Status: Pending)\nBlocking task: T002 (Status: In-Progress)'

echo
echo "TEST 8: Missing dependency"

cat > "$DATA_DIR/tasks.txt" <<'EOF'
T002|P001|Task Two|High|Pending|2026-12-15|Lab|T999|none|2026-12-01|-
EOF

check_result \
    "Missing dependency is reported as blocked" \
    "T002" 0 \
    "Blocking task: T999 (Status: Missing)"

echo
echo "TEST 9: Empty tasks file"

: > "$DATA_DIR/tasks.txt"

check_result \
    "Empty tasks file returns missing" \
    "T001" 2 ""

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
