
#!/bin/bash

TEST_DIR=$(mktemp -d)
DATA_DIR="$TEST_DIR"
PASS=0
FAIL=0

can_delete() {
    local task_id="$1"

    awk -F'|' -v target="$task_id" '
        {
            status[$1]=$5
            title[$1]=$3
            deps[$1]=$8
            exists[$1]=1
        }

        END {
            if (!(target in exists))
                exit 2

            found=0
            for (id in exists) {
                if (id == target ||
                    deps[id] == "" ||
                    deps[id] == "-")
                    continue

                count=split(deps[id], ids, ",")

                for (i=1; i<=count; i++) {
                    if (ids[i] == target) {
                        printf "Dependent task: %s | %s | %s\n",
                            id, title[id], status[id]
                        found=1
                        break
                    }
                }
            }

            if (found)
                exit 1

            exit 0
        }
    ' "$DATA_DIR/tasks.txt"
}

run_test() {
    local name="$1"
    local task_id="$2"
    local expected_status="$3"
    local expected_output="$4"

    can_delete "$task_id" > "$TEST_DIR/output.txt"
    local actual_status=$?
    local actual_output
    actual_output=$(cat "$TEST_DIR/output.txt")

    if [[ "$actual_status" -eq "$expected_status" &&
          "$actual_output" == "$expected_output" ]]; then
        echo "PASS: $name"
        ((PASS++))
    else
        echo "FAIL: $name"
        echo "Expected exit status: $expected_status"
        echo "Actual exit status: $actual_status"
        echo "Expected output: [$expected_output]"
        echo "Actual output: [$actual_output]"
        ((FAIL++))
    fi
}

echo "TEST 1: Task has no dependents"
cat > "$DATA_DIR/tasks.txt" <<EOF
T001|P001|Task One|High|Pending|2026-12-10|Study|-|none|2026-12-01|-
T002|P001|Task Two|Low|Pending|2026-12-11|Study|-|none|2026-12-01|-
EOF
run_test "No dependents" "T001" 0 ""

echo "TEST 2: One task depends on target"
cat > "$DATA_DIR/tasks.txt" <<EOF
T001|P001|Task One|High|Pending|2026-12-10|Study|-|none|2026-12-01|-
T002|P001|Task Two|Low|Pending|2026-12-11|Study|T001|none|2026-12-01|-
EOF
run_test "One dependent" "T001" 1 "Dependent task: T002 | Task Two | Pending"

echo "TEST 3: Multiple tasks depend on target"
cat > "$DATA_DIR/tasks.txt" <<EOF
T001|P001|Task One|High|Pending|2026-12-10|Study|-|none|2026-12-01|-
T002|P001|Task Two|Low|Pending|2026-12-11|Study|T001|none|2026-12-01|-
T003|P001|Task Three|Medium|In-Progress|2026-12-12|Study|T001|none|2026-12-01|-
EOF
can_delete "T001" > "$TEST_DIR/output.txt"
status=$?
actual=$(sort "$TEST_DIR/output.txt")
expected=$(printf '%s\n' \
    "Dependent task: T002 | Task Two | Pending" \
    "Dependent task: T003 | Task Three | In-Progress" | sort)

if [[ $status -eq 1 && "$actual" == "$expected" ]]; then
    echo "PASS: Multiple dependents"
    ((PASS++))
else
    echo "FAIL: Multiple dependents"
    echo "Expected: [$expected]"
    echo "Actual: [$actual]"
    echo "Exit status: $status"
    ((FAIL++))
fi

echo "TEST 4: Target appears in second dependency position"
cat > "$DATA_DIR/tasks.txt" <<EOF
T001|P001|Task One|High|Pending|2026-12-10|Study|-|none|2026-12-01|-
T002|P001|Task Two|Low|Pending|2026-12-11|Study|T003,T001|none|2026-12-01|-
T003|P001|Task Three|Medium|Pending|2026-12-12|Study|-|none|2026-12-01|-
EOF
run_test "Second dependency position" "T001" 1 "Dependent task: T002 | Task Two | Pending"

echo "TEST 5: Unrelated task does not block deletion"
cat > "$DATA_DIR/tasks.txt" <<EOF
T001|P001|Task One|High|Pending|2026-12-10|Study|-|none|2026-12-01|-
T002|P001|Task Two|Low|Pending|2026-12-11|Study|T003|none|2026-12-01|-
T003|P001|Task Three|Medium|Pending|2026-12-12|Study|-|none|2026-12-01|-
EOF
run_test "Unrelated dependency" "T001" 0 ""

echo "TEST 6: Missing target task"
cat > "$DATA_DIR/tasks.txt" <<EOF
T001|P001|Task One|High|Pending|2026-12-10|Study|-|none|2026-12-01|-
EOF
run_test "Missing target" "T999" 2 ""

echo "TEST 7: Empty tasks file"
: > "$DATA_DIR/tasks.txt"
run_test "Empty tasks file" "T001" 2 ""

echo "TEST 8: Dependencies are empty or dash"
cat > "$DATA_DIR/tasks.txt" <<EOF
T001|P001|Task One|High|Pending|2026-12-10|Study|-|none|2026-12-01|-
T002|P001|Task Two|Low|Pending|2026-12-11|Study||none|2026-12-01|-
T003|P001|Task Three|Medium|Pending|2026-12-12|Study|-|none|2026-12-01|-
EOF
run_test "Empty and dash dependencies" "T001" 0 ""

echo "-----------------------------"
echo "SUMMARY: $PASS Passed, $FAIL Failed"
echo "-----------------------------"

rm -rf "$TEST_DIR"

[[ "$FAIL" -eq 0 ]]
