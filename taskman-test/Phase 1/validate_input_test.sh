
#!/bin/bash

TEST_ROOT="$(mktemp -d)"
DATA_DIR="$TEST_ROOT/data"
REF_DATE="2026-12-07"

mkdir -p "$DATA_DIR"

passed=0
failed=0

: > "$DATA_DIR/tasks.txt"

printf 'P001|Project One|Sara|2026-12-01|Active\n' > "$DATA_DIR/projects.txt"
printf 'P002|Project Two|Sara|2026-12-01|Archived\n' >> "$DATA_DIR/projects.txt"

printf 'T001|P001|Task One|High|Pending|2026-12-10|Lab|-|none|2026-12-01|-\n' > "$DATA_DIR/tasks.txt"
printf 'T002|P001|Task Two|Low|Pending|2026-12-12|Lab|-|none|2026-12-01|-\n' >> "$DATA_DIR/tasks.txt"

is_valid_date() {
    local date_value="$1"
    [[ "$date_value" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    [ "$(date -d "$date_value" +%F 2>/dev/null)" = "$date_value" ]
}

validate_input() {
    local field="$1"
    local value
    local dep
    local found
    local -a deps
    local -A seen

    while true; do
        if ! IFS= read -r -p "Enter $field: " value; then
            return 1
        fi

        case "$field" in
            title|project_name|category|owner)
                if [[ -n "$value" &&
                      "$value" != *"|"* &&
                      "$value" =~ [^[:space:]] ]]; then
                    printf '%s\n' "$value"
                    return 0
                fi
                echo "Input must not be empty or contain |." >&2
                ;;

            priority)
                case "${value,,}" in
                    high)
                        echo "High"
                        return 0
                        ;;
                    medium)
                        echo "Medium"
                        return 0
                        ;;
                    low)
                        echo "Low"
                        return 0
                        ;;
                    *)
                        echo "Enter High, Medium, or Low." >&2
                        ;;
                esac
                ;;

            status)
                case "${value,,}" in
                    pending)
                        echo "Pending"
                        return 0
                        ;;
                    in-progress)
                        echo "In-Progress"
                        return 0
                        ;;
                    completed)
                        echo "Completed"
                        return 0
                        ;;
                    *)
                        echo "Enter Pending, In-Progress, or Completed." >&2
                        ;;
                esac
                ;;

            project_status)
                case "${value,,}" in
                    active)
                        echo "Active"
                        return 0
                        ;;
                    archived)
                        echo "Archived"
                        return 0
                        ;;
                    *)
                        echo "Enter Active or Archived." >&2
                        ;;
                esac
                ;;

            recurrence)
                case "${value,,}" in
                    none|daily|weekly|monthly)
                        echo "${value,,}"
                        return 0
                        ;;
                    *)
                        echo "Enter none, daily, weekly, or monthly." >&2
                        ;;
                esac
                ;;

            date|due_date|created_date)
                if is_valid_date "$value"; then
                    if [[ "$field" == "due_date" &&
                          "$value" < "$REF_DATE" ]]; then
                        echo "Due date cannot be earlier than $REF_DATE." >&2
                    else
                        printf '%s\n' "$value"
                        return 0
                    fi
                else
                    echo "Enter a real date in YYYY-MM-DD format." >&2
                fi
                ;;

            project_id)
                found=$(awk -F'|' -v id="$value" '
                    $1 == id && $5 == "Active" {found=1}
                    END {print found+0}
                ' "$DATA_DIR/projects.txt")

                if [[ "$found" == "1" ]]; then
                    printf '%s\n' "$value"
                    return 0
                fi
                echo "Project must exist and be Active." >&2
                ;;

            dependencies)
                if [[ "$value" == "-" ]]; then
                    echo "-"
                    return 0
                fi

                if [[ ! "$value" =~ ^T[0-9]{3,}(,T[0-9]{3,})*$ ]]; then
                    echo "Use T001,T002 or -." >&2
                    continue
                fi

                IFS=',' read -r -a deps <<< "$value"
                seen=()
                found=1

                for dep in "${deps[@]}"; do
                    if [[ -n "${seen[$dep]+yes}" ]]; then
                        found=0
                        break
                    fi

                    seen[$dep]=1

                    if ! awk -F'|' -v id="$dep" '
                        $1 == id {found=1}
                        END {exit !found}
                    ' "$DATA_DIR/tasks.txt"; then
                        found=0
                        break
                    fi
                done

                if [[ "$found" == "1" ]]; then
                    printf '%s\n' "$value"
                    return 0
                fi

                echo "IDs must exist and must not be repeated." >&2
                ;;

            *)
                echo "Unknown validation field: $field" >&2
                return 1
                ;;
        esac
    done
}

check_input() {
    local description="$1"
    local field="$2"
    local input="$3"
    local expected="$4"
    local output
    local status

    output=$(printf '%b' "$input" | validate_input "$field" 2>/dev/null)
    status=$?

    if [ "$status" -eq 0 ] && [ "$output" = "$expected" ]; then
        echo "PASS: $description"
        ((passed++))
    else
        echo "FAIL: $description"
        echo "Expected: [$expected]"
        echo "Received: [$output]"
        ((failed++))
    fi
}

check_rejected_then_accepted() {
    local description="$1"
    local field="$2"
    local input="$3"
    local expected="$4"
    local output
    local status

    output=$(printf '%b' "$input" | validate_input "$field" 2>/dev/null)
    status=$?

    if [ "$status" -eq 0 ] && [ "$output" = "$expected" ]; then
        echo "PASS: $description"
        ((passed++))
    else
        echo "FAIL: $description"
        echo "Expected: [$expected]"
        echo "Received: [$output]"
        ((failed++))
    fi
}

echo "TEST 1: Text fields"

check_input "Valid title" title "Finish lab task\n" "Finish lab task"
check_input "Valid project name" project_name "Linux Project\n" "Linux Project"
check_input "Valid category" category "University Lab\n" "University Lab"
check_input "Valid owner" owner "Sara Imad\n" "Sara Imad"

check_rejected_then_accepted "Empty title rejected, valid title accepted" title $'\nValid Title\n' "Valid Title"
check_rejected_then_accepted "Title containing pipe rejected" title $'Bad|Title\nGood Title\n' "Good Title"
check_rejected_then_accepted "Whitespace-only title rejected" title $'   \nValid Title\n' "Valid Title"

echo
echo "TEST 2: Priority"

check_input "High priority" priority "High\n" "High"
check_input "Medium priority" priority "MEDIUM\n" "Medium"
check_input "Low priority" priority "low\n" "Low"
check_rejected_then_accepted "Invalid priority rejected" priority "Urgent\nHigh\n" "High"

echo
echo "TEST 3: Task status"

check_input "Pending status" status "Pending\n" "Pending"
check_input "In-Progress status" status "IN-PROGRESS\n" "In-Progress"
check_input "Completed status" status "completed\n" "Completed"
check_rejected_then_accepted "Invalid status rejected" status "Started\nPending\n" "Pending"

echo
echo "TEST 4: Project status"

check_input "Active project status" project_status "active\n" "Active"
check_input "Archived project status" project_status "ARCHIVED\n" "Archived"
check_rejected_then_accepted "Invalid project status rejected" project_status "Closed\nActive\n" "Active"

echo
echo "TEST 5: Recurrence"

check_input "No recurrence" recurrence "NONE\n" "none"
check_input "Daily recurrence" recurrence "DAILY\n" "daily"
check_input "Weekly recurrence" recurrence "Weekly\n" "weekly"
check_input "Monthly recurrence" recurrence "monthly\n" "monthly"
check_rejected_then_accepted "Invalid recurrence rejected" recurrence "yearly\nweekly\n" "weekly"

echo
echo "TEST 6: Dates"

check_input "Valid date" date "2026-12-07\n" "2026-12-07"
check_input "Valid created date" created_date "2026-01-01\n" "2026-01-01"
check_input "Due date equal to reference date" due_date "2026-12-07\n" "2026-12-07"
check_input "Future due date" due_date "2026-12-10\n" "2026-12-10"
check_rejected_then_accepted "Invalid date rejected" date "2026-02-30\n2026-02-28\n" "2026-02-28"
check_rejected_then_accepted "Past due date rejected" due_date "2026-12-06\n2026-12-08\n" "2026-12-08"

echo
echo "TEST 7: Project ID"

check_input "Existing active project accepted" project_id "P001\n" "P001"
check_rejected_then_accepted "Archived project rejected" project_id "P002\nP001\n" "P001"
check_rejected_then_accepted "Unknown project rejected" project_id "P999\nP001\n" "P001"

echo
echo "TEST 8: Dependencies"

check_input "No dependencies accepted" dependencies "-\n" "-"
check_input "One existing dependency accepted" dependencies "T001\n" "T001"
check_input "Multiple existing dependencies accepted" dependencies "T001,T002\n" "T001,T002"

check_rejected_then_accepted "Invalid dependency format rejected" dependencies "T1\nT001\n" "T001"
check_rejected_then_accepted "Duplicate dependencies rejected" dependencies "T001,T001\nT001\n" "T001"
check_rejected_then_accepted "Missing task ID rejected" dependencies "T999\nT001\n" "T001"

echo
echo "TEST 9: Unknown field and end of input"

output=$(printf 'value\n' | validate_input unknown_field 2>/dev/null)
status=$?
result=1
[ "$status" -ne 0 ] && result=0
if [ "$result" -eq 0 ]; then
    echo "PASS: Unknown field rejected"
    ((passed++))
else
    echo "FAIL: Unknown field rejected"
    ((failed++))
fi

output=$(validate_input title </dev/null 2>/dev/null)
status=$?
result=1
[ "$status" -ne 0 ] && result=0
if [ "$result" -eq 0 ]; then
    echo "PASS: End of input handled"
    ((passed++))
else
    echo "FAIL: End of input handled"
    ((failed++))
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
