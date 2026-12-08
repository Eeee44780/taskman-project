# Taskman – Phase 1 Function Testing Report

## 1. Purpose and testing approach

This report documents the Phase 1 function tests created for the Bash-based Taskman project. The goal was to check whether each implemented function behaves correctly across its expected normal, boundary, and error cases—not simply whether the function exists.

For every function, the report records:

- The function's purpose and the relevant part of its implementation.
- The test cases used to exercise expected and invalid situations.
- The actual terminal output produced when the test file was run.
- The final pass/fail result and what that result demonstrates.

### AI-assisted test cases

We used AI to prepare test cases for our implemented functions to save time and improve testing efficiency. We reviewed and ran the tests ourselves; the results below are from the actual executions.

### Test setup adjustment: `TODAY=""`

During the first executions, several test files stopped before reaching the function under test and displayed:

```text
./taskman.sh: line 43: TODAY: unbound variable
```

The test scripts use `set -u`, which treats an unset variable as an error. The sourced `taskman.sh` reads `TODAY`, but the test environment had not defined it. We therefore added the following initialization near the beginning of the affected test files, immediately after `set -u`:

```bash
TODAY=""
```

This was a test-environment setup adjustment, not a change to the Taskman function being tested. It allowed the tests to continue with `TODAY` explicitly empty, so the program could use the intended reference-date fallback logic where applicable.

**Testing style:** The test scripts and reviewed helper implementations use Bash with `IFS` and `read -r`; they do not rely on `awk`.

## 2. How to run the tests

From the project root:

```bash
bash "taskman-test/Phase 1/date_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/reference_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/init_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/safe_write_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/log_activity_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/next_id_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/validate_input_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/is_blocked_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/can_complete_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/can_delete_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/shift_due_date_test.sh" ./taskman.sh
bash "taskman-test/Phase 1/main_menu_test.sh" ./taskman.sh
```

Each script prints `PASS` or `FAIL` for its checks, followed by a summary.

The tests source a temporary copy of `taskman.sh` and use a temporary data directory. They are intended not to change the project's real data files.

## 3. Test results overview

| Test file | Function tested | Checks included | Actual result |
|---|---|---|---|
| `date_test.sh` | `is_valid_date()` | Valid date, impossible date, wrong format, empty value | PASS — 4 passed, 0 failed |
| `reference_test.sh` | `get_reference_date()` | `OPT_DATE`, `TODAY`, system-date fallback | PASS — 3 passed, 0 failed |
| `init_test.sh` | `init_data_dir()` | Create directory/files; preserve existing file | PASS — 7 passed, 0 failed |
| `safe_write_test.sh` | `safe_write()` | Replace file content; failure handling | PASS — 3 passed, 0 failed |
| `log_activity_test.sh` | `log_activity()` | Append timestamped activity record | PASS — 3 passed, 0 failed |
| `next_id_test.sh` | `next_id()` | First IDs, independent counters, no ID reuse, invalid kind | PASS — 5 passed, 0 failed |
| `validate_input_test.sh` | `validate_input()` | Priority, status, recurrence, title, date, project and dependency IDs | PASS — 8 passed, 0 failed |
| `is_blocked_test.sh` | `is_blocked()` | Completed, pending and missing dependencies; unknown task | PASS — 4 passed, 0 failed |
| `can_complete_test.sh` | `can_complete()` | Allowed completion, unfinished/missing dependencies, unknown task | PASS — 4 passed, 0 failed |
| `can_delete_test.sh` | `can_delete()` | Task with dependents, task without dependents, unknown task | PASS — 3 passed, 0 failed |
| `shift_due_date_test.sh` | `shift_due_date()` | Daily, weekly, monthly, leap year, `none`, invalid input | PASS — 8 passed, 0 failed |
| `main_menu_test.sh` | `main_menu()` | Invalid choice and exit option | PASS — 2 passed, 0 failed |

### How results are reported

The result table below and the function sections that follow contain the actual terminal summaries shared after running each test file against `./taskman.sh`. A `PASS` result means the listed assertions in that particular test file passed; it does not mean that every feature of the complete Taskman project has been tested.

## 4. Function-by-function explanation

### 4.1 `is_valid_date()` — `date_test.sh`

**Purpose:** Checks that a date follows `YYYY-MM-DD` and represents a real calendar date.

**Relevant code from `taskman.sh`:**

```bash
is_valid_date() {
    local date_value="$1"
    [[ "$date_value" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    [ "$(date -u -d "$date_value" +%F 2>/dev/null)" = "$date_value" ]
}
```

**Test code from `date_test.sh`:**

```bash
echo "===== is_valid_date tests ====="
status "Accept valid date" 0 is_valid_date "2026-12-08"
status "Reject impossible date" 1 is_valid_date "2026-02-30"
status "Reject wrong format" 1 is_valid_date "08-12-2026"
status "Reject empty date" 1 is_valid_date ""
summary
```

**What the test checks:**

- `2026-12-08` is accepted.
- `2026-02-30` is rejected because that date does not exist.
- `08-12-2026` is rejected because it does not use the required format.
- An empty date is rejected.

**Expected behavior:** Return status `0` for a valid date and non-zero for an invalid date.

**Command used to run the test:**

```bash
TODAY="" bash "taskman-test/Phase 1/date_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== is_valid_date tests =====
PASS: Accept valid date
PASS: Reject impossible date
PASS: Reject wrong format
PASS: Reject empty date
Passed: 4
Failed: 0
```

**Actual result:** PASS — 4 checks passed, 0 failed.

**Execution note:** The first run stopped because `TODAY` was unset while the sourced script was running with `set -u`. The test was then run with `TODAY=""` defined in the environment, and all four date-validation checks passed. This result applies to `is_valid_date()` only; it does not indicate that the other test files have passed.

### 4.2 `get_reference_date()` — `reference_test.sh`

**Purpose:** Selects the reference date in this order:

1. `OPT_DATE`, when supplied.
2. `TODAY`, when `OPT_DATE` is empty.
3. The system date, when neither variable supplies a date.

It stores the selected value in `REF_DATE`. An invalid date prints an error and exits with status `2`.

**Relevant code:**

```bash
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
```

**Test code from `reference_test.sh`:**

```bash
echo "===== get_reference_date tests ====="
OPT_DATE="2026-12-08"
get_reference_date
eq "Use OPT_DATE when supplied" "2026-12-08" "$REF_DATE"

OPT_DATE=""
TODAY="2026-12-09"
get_reference_date
eq "Use TODAY when OPT_DATE is empty" "2026-12-09" "$REF_DATE"

TODAY=""
OPT_DATE=""
get_reference_date
eq "Fall back to system date" "$(date +%F)" "$REF_DATE"
summary
```

**What the test checks:** All three date-selection paths:

1. Use `OPT_DATE` when it is supplied.
2. Use `TODAY` when `OPT_DATE` is empty.
3. Use the system date when both are empty or unavailable.

**Command used to run the test:**

```bash
TODAY="" bash "taskman-test/Phase 1/reference_test.sh" ./taskman.sh
```

**Test setup adjustment:**

The test file was updated to define `TODAY` as an empty string immediately after `set -u`:

```bash
#!/bin/bash
set -u
TODAY=""
```

The fallback case still sets `TODAY=""`, so it checks the system-date fallback when `OPT_DATE` and `TODAY` are empty.

**Command used to run the test:**

```bash
bash "taskman-test/Phase 1/reference_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== get_reference_date tests =====
PASS: Use OPT_DATE when supplied
PASS: Use TODAY when OPT_DATE is empty
PASS: Fall back to system date
Passed: 3
Failed: 0
```

**Actual result:** PASS — 3 checks passed, 0 failed.

**Execution note:** The initial run stopped because `TODAY` was unset while the sourced script was running with `set -u`. Defining `TODAY=""` at the start of the test file resolved the test setup issue. The three reference-date selection cases then passed. No change to `taskman.sh` was needed for this test.

### 4.3 `init_data_dir()` — `init_test.sh`

**Purpose:** Creates the data directory and any missing data files without overwriting files that already exist.

**Relevant code:**

```bash
init_data_dir() {
    mkdir -p "$DATA_DIR" || return 1
    local file
    for file in projects.txt tasks.txt activity.log notifications.log counters.txt; do
        [ -f "$DATA_DIR/$file" ] || : > "$DATA_DIR/$file" || return 1
    done

    return 0
}
```

**Test code from `init_test.sh`:**

```bash
echo "===== init_data_dir tests ====="

# Test creation of the missing data directory and its files.
init_data_dir
[ -d "$DATA_DIR" ] && pass "Create missing data directory and files" ||
    fail "Create missing data directory and files"

for file in projects.txt tasks.txt activity.log notifications.log counters.txt; do
    if [ -f "$DATA_DIR/$file" ]; then
        pass "Create $file"
    else
        fail "Create $file"
    fi
done

# Check that running initialization again does not overwrite existing data.
printf '%s\\n' "keep this content" > "$DATA_DIR/projects.txt"
init_data_dir
eq "Do not overwrite existing files" "keep this content" "$(cat "$DATA_DIR/projects.txt")"

summary
```

**What the test checks:**

- The data directory is created if missing.
- The five required files are created: `projects.txt`, `tasks.txt`, `activity.log`, `notifications.log`, and `counters.txt`.
- Existing file content is preserved when initialization runs again.

**Command used to run the test:**

```bash
bash "taskman-test/Phase 1/init_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== init_data_dir tests =====
PASS: Create missing data directory and files
PASS: Create projects.txt
PASS: Create tasks.txt
PASS: Create activity.log
PASS: Create notifications.log
PASS: Create counters.txt
PASS: Do not overwrite existing files
Passed: 7
Failed: 0
```

**Actual result:** PASS — 7 checks passed, 0 failed.

**Execution note:** The first run stopped because `TODAY` was unset while the sourced script was running with `set -u`. Defining `TODAY=""` at the beginning of `init_test.sh` resolved the test setup issue. The initialization checks then completed successfully. No change to `taskman.sh` was needed for this test.

### 4.4 `safe_write()` — `safe_write_test.sh`

**Purpose:** Writes new content to a temporary file inside `DATA_DIR`, then moves it over the target file. This helps avoid leaving a partially written target file.

**Relevant code:**

```bash
safe_write() {
    local target_file="$1"
    local temp_file
    temp_file=$(mktemp "$DATA_DIR/.tmp.XXXXXX") || return 1
    if ! cat > "$temp_file"; then
        rm -f "$temp_file"
        return 1
    fi

    if [ -e "$target_file" ]; then
        chmod --reference="$target_file" "$temp_file" 2>/dev/null ||
            chmod 644 "$temp_file"
    else
        chmod 644 "$temp_file"
    fi

    if ! mv -f -- "$temp_file" "$target_file"; then
        rm -f "$temp_file"
        return 1
    fi
    return 0
}
```

**Test code from `safe_write_test.sh`:**

```bash
printf 'old-content\\n' > "$DATA_DIR/tasks.txt"
printf 'new-content\\n' | safe_write "$DATA_DIR/tasks.txt"
eq "Replace target content" "new-content" "$(cat "$DATA_DIR/tasks.txt")"

# A missing parent directory makes the final move fail.
printf 'replacement\\n' | safe_write "$DATA_DIR/missing_directory/target.txt" >/dev/null 2>&1
result=$?

[ "$result" -ne 0 ] && pass "Return failure when target cannot be replaced" || fail "Return failure when target cannot be replaced"

[ ! -e "$DATA_DIR/missing_directory/target.txt" ] && pass "Do not create target after failed write" || fail "Do not create target after failed write"
```

**What the test checks:**

- Existing file content is replaced with the new content.
- The function returns a non-zero status when the destination's parent directory does not exist and the final move cannot complete.
- No target file is created after the failed write.

**Command used to run the test:**

```bash
bash "taskman-test/Phase 1/safe_write_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== safe_write tests =====
PASS: Replace target content
PASS: Return failure when target cannot be replaced
PASS: Do not create target after failed write
Passed: 3
Failed: 0
```

**Actual result:** PASS — 3 checks passed, 0 failed.

**Execution note:** The earlier failure scenario attempted to use an existing directory as the target. On Linux, `mv` can move the temporary file inside that directory, so it did not reliably cause a failure. The test was changed to use a destination whose parent directory does not exist. The revised test reliably exercised the failure path. No change to `taskman.sh` was needed for this test.

### 4.5 `log_activity()` — `log_activity_test.sh`

**Purpose:** Appends a timestamped record of a successful operation to `activity.log`.

**Relevant code:**

```bash
log_activity() {
    local action="$1"
    local id="$2"
    local details="$3"
    local timestamp

    timestamp=$(date '+%Y-%m-%d %H:%M:%S') || return 1
    printf '[%s] %s %s - %s\n' \
        "$timestamp" "$action" "$id" "$details" \
        >> "$DATA_DIR/activity.log" || return 1

    return 0
}
```

**What the test checks:**

- The function appends an entry.
- The entry contains the action, ID, and details.
- One call adds one line.

**Expected format:**

```text
[YYYY-MM-DD HH:MM:SS] ACTION ID - DETAILS
```

**Test code from `log_activity_test.sh`:**

```bash
echo "===== log_activity tests ====="

log_activity "ADD_TASK" "T001" "Test task"
pass "Append activity entry"

line=$(tail -n 1 "$DATA_DIR/activity.log")
case "$line" in
    *"ADD_TASK"*"$"T001""*"Test task"*) pass "Write action, ID, and details" ;;
    *) fail "Write action, ID, and details" ;;
esac

count=$(wc -l < "$DATA_DIR/activity.log")
eq "Append one line" "1" "$count"

summary
```

**What the test checks:**

- `log_activity()` appends a new activity entry to `activity.log`.
- The entry includes the action, ID, and details supplied to the function.
- One function call appends exactly one line.

**Command used to run the test:**

```bash
bash "taskman-test/Phase 1/log_activity_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== log_activity tests =====
PASS: Append activity entry
PASS: Write action, ID, and details
PASS: Append one line
Passed: 3
Failed: 0
```

**Actual result:** PASS — 3 checks passed, 0 failed.

**Execution note:** The first run stopped because `TODAY` was unset while the sourced script was running with `set -u`. Defining `TODAY=""` at the beginning of `log_activity_test.sh` resolved the test setup issue. The activity logging checks then completed successfully. No change to `taskman.sh` was needed for this test.

### 4.6 `next_id()` — `next_id_test.sh`

**Purpose:** Generates a new project ID (`P###`) or task ID (`T###`). It reads the saved counters and also checks IDs already present in the data files to avoid reusing an existing ID.

**Relevant code sections:**

```bash
while IFS='=' read -r key value || [ -n "$key" ]; do
    case "$key" in
        LAST_PROJECT) last_project="$value" ;;
        LAST_TASK) last_task="$value" ;;
    esac
done < "$counter_file"
```

```bash
while IFS='|' read -r id _ || [ -n "$id" ]; do
    if [[ "$id" =~ ^P([0-9]+)$ ]]; then
        number=$((10#${BASH_REMATCH[1]}))
        (( number > max_project )) && max_project=$number
    fi
done < "$DATA_DIR/projects.txt"
```

**What the test checks:**

- The first project ID is `P001`.
- The first task ID is `T001`.
- If `P007` already exists, the next project ID is `P008`.
- If `T012` already exists, the next task ID is `T013`.
- An unsupported ID kind is rejected.

**Expected behavior:** Project and task counters advance independently, and an ID already in the data file is not reused.


**Command used to run the test:**

```bash
bash "taskman-test/Phase 1/next_id_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== next_id tests =====
PASS: First project ID
PASS: First task ID
PASS: Do not reuse existing project IDs
PASS: Do not reuse existing task IDs
PASS: Reject unknown ID kind
Passed: 5
Failed: 0
```

**Actual result:** PASS — 5 checks passed, 0 failed.

**What the observed checks cover:**

- Generation of the first project ID.
- Generation of the first task ID.
- Avoiding reuse of existing project IDs.
- Avoiding reuse of existing task IDs.
- Rejecting an unsupported ID kind.

**Execution note:** The initial run stopped because `TODAY` was unset while the sourced script was running with `set -u`. After defining `TODAY=""` at the beginning of `next_id_test.sh`, all five ID-generation checks completed successfully. No change to `taskman.sh` was needed for this test.
### 4.7 `validate_input()` — `validate_input_test.sh`

**Purpose:** Reads a value and validates it according to the requested field. It repeats the prompt until the value is valid, or returns failure if input ends.

**Relevant code sections:**

Priority validation:

```bash
priority)
    case "${value,,}" in
        high)   echo "High"; return 0 ;;
        medium) echo "Medium"; return 0 ;;
        low)    echo "Low"; return 0 ;;
        *) echo "Enter High, Medium, or Low." >&2 ;;
    esac
    ;;
```

Status validation:

```bash
status)
    case "${value,,}" in
        pending)     echo "Pending"; return 0 ;;
        in-progress) echo "In-Progress"; return 0 ;;
        completed)   echo "Completed"; return 0 ;;
        *) echo "Enter Pending, In-Progress, or Completed." >&2 ;;
    esac
    ;;
```

Dependency input parsing:

```bash
IFS=',' read -r -a deps <<< "$value"
```

**What the test checks:**

- Priority input is normalized to `High`, `Medium`, or `Low`.
- Status input is normalized to the accepted status spelling.
- Recurrence is accepted case-insensitively.
- A non-empty title containing spaces is accepted.
- A due date on or after `REF_DATE` is accepted.
- A project ID must refer to an existing Active project.
- Dependency IDs must exist; `-` means no dependencies.


**Command used to run the test:**

```bash
bash "taskman-test/Phase 1/validate_input_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== validate_input tests =====
PASS: Accept and normalize priority
PASS: Accept and normalize status
PASS: Accept recurrence case-insensitively
PASS: Accept title with spaces
PASS: Accept due date not before reference date
PASS: Accept existing active project ID
PASS: Accept existing dependency ID
PASS: Accept no dependencies marker
Passed: 8
Failed: 0
```

**Actual result:** PASS — 8 checks passed, 0 failed.

**What the observed checks cover:**

- Accepting and normalizing priority.
- Accepting and normalizing status.
- Case-insensitive recurrence input.
- Accepting a title containing spaces.
- Accepting a due date that is not earlier than the reference date.
- Accepting an existing active project ID.
- Accepting an existing dependency ID.
- Accepting the marker for no dependencies.

**Execution note:** The initial run stopped because `TODAY` was unset while the sourced script was running with `set -u`. After defining `TODAY=""` at the beginning of `validate_input_test.sh`, all eight validation checks completed successfully. No change to `taskman.sh` was needed for this test.
### 4.8 `is_blocked()` — `is_blocked_test.sh`

**Purpose:** Checks whether a task has dependencies that are not completed. It returns:

- `0` when the task is blocked.
- `1` when the task is not blocked.
- `2` when the task ID does not exist.

**Relevant code sections:**

```bash
while IFS='|' read -r id _ _ _ task_status _ _ task_deps _ ||
      [ -n "$id" ]; do
    [ -z "$id" ] && continue
    status["$id"]="$task_status"
    deps["$id"]="$task_deps"
done < "$DATA_DIR/tasks.txt"
```

```bash
if [ -z "${status[$dep]+yes}" ]; then
    printf 'Blocking task: %s (Status: Missing)\n' "$dep"
    blocked=0
elif [ "${status[$dep]}" != "Completed" ]; then
    printf 'Blocking task: %s (Status: %s)\n' "$dep" "${status[$dep]}"
    blocked=0
fi
```

**What the test checks:**

- A completed dependency does not block a task.
- A pending dependency blocks a task.
- A missing dependency is treated as blocking.
- An unknown task ID returns status `2`.


**Command used to run the test:**

```bash
bash "taskman-test/Phase 1/is_blocked_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== is_blocked tests =====
PASS: Completed dependency does not block T002
PASS: Pending dependency blocks T003
PASS: Missing dependency blocks T004
PASS: Unknown task returns exit 2
Passed: 4
Failed: 0
```

**Actual result:** PASS — 4 checks passed, 0 failed.

**What the observed checks cover:**

- A completed dependency does not block task `T002`.
- A pending dependency blocks task `T003`.
- A missing dependency blocks task `T004`.
- An unknown task ID returns exit status `2`.

No change to `taskman.sh` was needed for this test.
### 4.9 `can_complete()` — `can_complete_test.sh`

**Purpose:** Checks whether all dependencies of a task are completed before allowing completion.

**Relevant code section:**

```bash
if [ -z "${status[$dep]+yes}" ]; then
    printf 'Cannot complete: %s (Status: Missing)\n' "$dep"
    allowed=1
elif [ "${status[$dep]}" != "Completed" ]; then
    printf 'Cannot complete: %s (Status: %s)\n' "$dep" "${status[$dep]}"
    allowed=1
fi
```

**What the test checks:**

- A task can be completed when its dependency is completed.
- A task cannot be completed while its dependency is pending.
- A missing dependency prevents completion.
- An unknown task ID returns status `2`.

**Expected behavior:** Return `0` if completion is allowed and `1` if a dependency is unfinished or missing.


**Command used to run the test:**

```bash
bash "taskman-test/Phase 1/can_complete_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== can_complete tests =====
PASS: T002 can complete because T001 is completed
PASS: T003 cannot complete while T002 is pending
PASS: Missing dependency prevents completing T004
PASS: Unknown task returns exit 2
Passed: 4
Failed: 0
```

**Actual result:** PASS — 4 checks passed, 0 failed.

**What the observed checks cover:**

- Task `T002` can complete when its dependency `T001` is completed.
- Task `T003` cannot complete while its dependency `T002` is pending.
- A missing dependency prevents task `T004` from completing.
- An unknown task ID returns exit status `2`.

No change to `taskman.sh` was needed for this test.
### 4.10 `can_delete()` — `can_delete_test.sh`

**Purpose:** Checks whether another task depends on the task being considered for deletion.

**Relevant code sections:**

```bash
for id in "${order[@]}"; do
    if [ "$id" = "$task_id" ] || [ -z "${deps[$id]}" ] ||
       [ "${deps[$id]}" = "-" ]; then
        continue
    fi

    IFS=',' read -r -a dep_list <<< "${deps[$id]}"
    for dep in "${dep_list[@]}"; do
        if [ "$dep" = "$task_id" ]; then
            printf 'Dependent task: %s | %s | %s\n' \
                "$id" "${titles[$id]}" "${status[$id]}"
            found=1
            break
        fi
    done
done
```

**What the test checks:**

- A task used as a dependency cannot be deleted.
- A task with no dependent tasks can be deleted.
- An unknown task ID returns status `2`.

**Expected behavior:** Return `0` when deletion is allowed and `1` when another task depends on it.


**Command used to run the test:**

```bash
bash "taskman-test/Phase 1/can_delete_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== can_delete tests =====
PASS: Cannot delete task used as dependency
PASS: Can delete task with no dependents
PASS: Unknown task returns exit 2
Passed: 3
Failed: 0
```

**Actual result:** PASS — 3 checks passed, 0 failed.

**What the observed checks cover:**

- A task used as a dependency by another task cannot be deleted.
- A task with no dependent tasks can be deleted.
- An unknown task ID returns exit status `2`.

No change to `taskman.sh` was needed for this test.
### 4.11 `shift_due_date()` — `shift_due_date_test.sh`

**Purpose:** Calculates the next due date for recurring tasks.

**Relevant code sections:**

```bash
case "$recurrence" in
    daily)
        date -u -d "$date_value + 1 day" +%F
        ;;
    weekly)
        date -u -d "$date_value + 7 days" +%F
        ;;
    monthly)
        # Determine the next month and its last valid day.
        # If the original day does not exist in that month,
        # use the last day of that month.
        ...
        ;;
    none)
        printf '%s\n' "$date_value"
        ;;
esac
```

**What the test checks:**

- Daily recurrence adds one day.
- Weekly recurrence adds seven days.
- Monthly recurrence handles dates near the end of a month.
- Leap-year February is handled.
- `none` keeps the original date.
- Invalid recurrence names and invalid dates are rejected.

**Important examples:**

| Input date | Recurrence | Expected next date |
|---|---|---|
| `2026-01-31` | daily | `2026-02-01` |
| `2026-01-31` | weekly | `2026-02-07` |
| `2026-01-31` | monthly | `2026-02-28` |
| `2024-01-31` | monthly | `2024-02-29` |
| `2026-01-31` | none | `2026-01-31` |


**Command used to run the test:**

```bash
bash "taskman-test/Phase 1/shift_due_date_test.sh" ./taskman.sh
```

**Actual terminal output:**

```text
===== shift_due_date tests =====
PASS: Daily recurrence
PASS: Weekly recurrence
PASS: Monthly day 31 adjusts to February end
PASS: Monthly leap-year adjustment
PASS: Monthly day 30 adjusts to February end
PASS: None keeps same date
PASS: Reject invalid recurrence
PASS: Reject invalid date
Passed: 8
Failed: 0
```

**Actual result:** PASS — 8 checks passed, 0 failed.

**What the observed checks cover:**

- Daily recurrence date shifting.
- Weekly recurrence date shifting.
- Monthly recurrence from day 31 adjusting to the end of February.
- Monthly recurrence adjustment in a leap year.
- Monthly recurrence from day 30 adjusting to the end of February.
- `None` recurrence keeping the same date.
- Rejecting an invalid recurrence value.
- Rejecting an invalid date.

No change to `taskman.sh` was needed for this test.
### 4.12 `main_menu()` — `main_menu_test.sh`

**Purpose:** Displays the menu repeatedly, accepts a choice, rejects invalid choices, and exits when the user enters `0`.

**Relevant code section:**

```bash
case "$choice" in
    0)
        echo "Goodbye."
        break
        ;;
    [1-9]|1[0-3])
        echo "Service $choice is not written yet."
        ;;
    *)
        echo "Invalid choice, try again."
        ;;
esac
```

**What the test checks:**

- An invalid choice displays an error message.
- Entering `0` exits the menu and displays `Goodbye.`.

**Important scope note:** In this version of `taskman.sh`, menu options 1–13 are placeholders. The test checks menu navigation only; it does not test the actual project/task services.


## 5. Current scope and limitations

The tests above cover the helper functions present in the current IFS-based version of `taskman.sh`.

They do **not** prove that the full project is complete. In the inspected source version:

- The menu options 1–13 still display `Service ... is not written yet.`
- The source shown does not include the complete project/task management services.
- The source shown does not include the command-line option parser (`getopts`) or notification mode.

Those features need their own implementation and tests before the project can be described as fully tested.

## 6. Final test record

| Metric | Result |
|---|---:|
| Number of Phase 1 test files | 12 |
| Test files executed and results shared | 12 |
| Total checks passed | 54 |
| Total checks failed | 0 |
| Overall result for these Phase 1 checks | PASS |

## 7. Conclusion

The Phase 1 test suite was used to check the core helper functions in the current IFS-based Taskman source. Across the 12 test files, **54 checks passed and 0 failed** in the terminal outputs recorded in this report.

The tests cover date validation and reference-date selection, data-directory initialization, safe file writing, activity logging, ID generation, input validation, dependency blocking and completion/deletion rules, recurring due-date calculation, and basic menu behavior.

The `TODAY=""` adjustment was made in the test setup because `set -u` caused the test process to stop when the variable was unset. Defining it as an empty string allowed the tests to run and exercise the intended code paths. This setup adjustment should be distinguished from a source-code bug fix.

**Scope limitation:** These results confirm only the cases listed in the Phase 1 test files. They do not establish that the full Taskman project is complete or that all project-management services, command-line options, notifications, cron behavior, and end-to-end workflows have been tested. Those areas require their own implementation review and tests.
