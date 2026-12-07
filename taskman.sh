#!/bin/bash

# taskman.sh - Task & Project Manager (Linux Lab project)

# A terminal-based manager for projects and tasks. Data is stored in
# plain text files; fields are separated by the pipe character "|".

# tasks.txt fields:
#   1 TASK_ID      2 PROJECT_ID    3 TITLE         4 PRIORITY
#   5 STATUS       6 DUE_DATE      7 CATEGORY      8 DEPENDS_ON
#   9 RECURRENCE  10 CREATED_DATE 11 COMPLETED_DATE

# projects.txt fields:
#   1 PROJECT_ID   2 NAME          3 OWNER         4 CREATED_DATE
#   5 STATUS

# Without options the script shows an interactive menu.
# With options (-h -f -t -l -R -n) it performs one read-only action.

# Paths
# SCRIPT_DIR is the folder that contains this script.
# DATA_DIR holds all data files.
SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
DATA_DIR="$SCRIPT_DIR/data"
OPT_DATE=""


# is_valid_date DATE
# Returns 0 if DATE is written as YYYY-MM-DD and is a real calendar date
is_valid_date() {
    local date_value="$1"
    [[ "$date_value" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    [ "$(date -d "$date_value" +%F 2>/dev/null)" = "$date_value" ]
}


# get_reference_date
# Sets REF_DATE using the -t option, TODAY variable, or system date.
# An invalid date stops the script with an error.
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



# init_data_dir
# Creates the data directory and any missing data files.
# Existing files are left untouched.
init_data_dir() {
    mkdir -p "$DATA_DIR" || return 1
    local file
    for file in projects.txt tasks.txt activity.log notifications.log counters.txt; do
        [ -f "$DATA_DIR/$file" ] || : > "$DATA_DIR/$file" || return 1
    done

    return 0
}


# safe_write TARGET_FILE
# Writes new data to a temporary file inside DATA_DIR.
# Replaces the original only if writing succeeds.
# Data processing must succeed before calling this function.
# Use it like: safe_write "$DATA_DIR/tasks.txt" < "$temp_file"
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



# log_activity ACTION ID DETAILS
# Adds a timestamped record of a successful operation to activity.log.
# Use it like: log_activity ADD_TASK T001 "Task added"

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


# next_id KIND
# KIND is "project" or "task"
# Reads counters.txt, increases the right counter, and saves both counters
# Checks existing IDs to avoid reusing an ID
# Use it like: new_id=$(next_id task)

next_id() {
    local kind="$1"
    local counter_file="$DATA_DIR/counters.txt"
    local last_project last_task
    local max_project max_task
    local new_number prefix
    local temp_file
    last_project=$(awk -F= '$1=="LAST_PROJECT" {value=$2} END {print value}' "$counter_file")
    last_task=$(awk -F= '$1=="LAST_TASK" {value=$2} END {print value}' "$counter_file")
    last_project="${last_project:-0}"
    last_task="${last_task:-0}"
    [[ "$last_project" =~ ^[0-9]+$ ]] || return 1
    [[ "$last_task" =~ ^[0-9]+$ ]] || return 1
    last_project=$((10#$last_project))
    last_task=$((10#$last_task))

    max_project=$(awk -F'|' '
        substr($1,1,1) == "P" {
            number = substr($1,2) + 0
            if (number > max) max = number
        }
        END {print max+0}
    ' "$DATA_DIR/projects.txt") || return 1
    max_task=$(awk -F'|' '
        substr($1,1,1) == "T" {
            number = substr($1,2) + 0
            if (number > max) max = number
        }
        END {print max+0}
    ' "$DATA_DIR/tasks.txt") || return 1
    (( last_project < max_project )) && last_project=$max_project
    (( last_task < max_task )) && last_task=$max_task
    case "$kind" in
        project)
            last_project=$((last_project + 1))
            new_number="$last_project"
            prefix="P"
            ;;
        task)
            last_task=$((last_task + 1))
            new_number="$last_task"
            prefix="T"
            ;;
        *)
            echo "next_id: unknown kind '$kind'" >&2
            return 1
            ;;
    esac

    temp_file=$(mktemp "$DATA_DIR/.tmp.XXXXXX") || return 1
    if ! printf 'LAST_PROJECT=%s\nLAST_TASK=%s\n' \
        "$last_project" "$last_task" > "$temp_file"; then
        rm -f "$temp_file"
        return 1
    fi
    if ! mv -f -- "$temp_file" "$counter_file"; then
        rm -f "$temp_file"
        return 1
    fi
    printf '%s%03d\n' "$prefix" "$new_number"
}



# validate_input FIELD
# Checks user input and asks again until a valid value is entered.
# Use it like: priority=$(validate_input priority)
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


# is_blocked TASK_ID
# Checks whether a task has unfinished dependencies
# Returns 0 if blocked and 1 if not blocked
# Displays the IDs and statuses of blocking tasks
# Use it like: is_blocked T003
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


# can_complete TASK_ID
# Checks whether all dependencies of a task are completed
# Returns 0 if the task can be completed and 1 otherwise
# Displays all unfinished dependencies and their statuses
# Use it like: can_complete T003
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
                if (!(ids[i] in status) || status[ids[i]] != "Completed") {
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


# can_delete TASK_ID
# Checks whether another task depends on the given task
# Returns 0 if the task can be deleted and 1 otherwise
# Displays all dependent tasks and their statuses
# Use it like: can_delete T001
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


# shift_due_date DATE RECURRENCE
# Moves a due date forward by one recurrence period
# Supports daily, weekly, monthly, and none
# Adjusts monthly dates to the last valid day of the month
# Use it like: shift_due_date 2026-01-31 monthly

shift_due_date() {
    local date_value="$1"
    local recurrence="${2,,}"
    local day next_month first_day last_day month_prefix

    is_valid_date "$date_value" || return 1
    case "$recurrence" in
        daily)
            date -d "$date_value + 1 day" +%F
            ;;

        weekly)
            date -d "$date_value + 7 days" +%F
            ;;

        monthly)
            day=$(date -d "$date_value" +%d) || return 1

            first_day=$(date -d "$date_value" +%Y-%m-01) || return 1

            next_month=$(date -d "$first_day + 1 month" +%F) || return 1

            last_day=$(date -d "$next_month + 1 month - 1 day" +%d) || return 1

            if (( 10#$day > 10#$last_day )); then
                day="$last_day"
            fi

            month_prefix="${next_month%-*}"
            printf '%s-%02d\n' "$month_prefix" "$((10#$day))"
            ;;

        none)
            printf '%s\n' "$date_value"
            ;;

        *)
            echo "Invalid recurrence type." >&2
            return 1
            ;;
    esac
}


# main_menu
# Shows the service menu in a loop and reads the user's choice
# Choice 0 exits; invalid choices ask the user to try again
# Services 1-13 are placeholders until their functions are written

main_menu() {
    local choice

    while true; do
        echo "           Task & Project Manager"
        echo " 1) Manage Projects     8) Deadline View"
        echo " 2) Add Task            9) Blocked Tasks Report"
        echo " 3) Update Task        10) Project Progress Report"
        echo " 4) Change Task Status 11) Statistics Summary"
        echo " 5) Delete Task        12) Export Completed Tasks"
        echo " 6) List Tasks         13) Activity History"
        echo " 7) Search Tasks        0) Exit"

        IFS= read -r -p "Choice: " choice || break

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
    done
}


get_reference_date
init_data_dir || {
    echo "Error: could not initialize data directory." >&2
    exit 1
}
main_menu
