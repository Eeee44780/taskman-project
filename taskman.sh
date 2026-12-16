#!/bin/bash

# taskman.sh - task & project manager (linux lab project)

# a terminal-based manager for projects and tasks, data is stored in
# plain text files and fields are separated by the pipe character "|"

# tasks.txt fields:
#   1 TASK_ID      2 PROJECT_ID    3 TITLE         4 PRIORITY
#   5 STATUS       6 DUE_DATE      7 CATEGORY      8 DEPENDS_ON
#   9 RECURRENCE  10 CREATED_DATE 11 COMPLETED_DATE

# projects.txt fields:
#   1 PROJECT_ID   2 NAME          3 OWNER         4 CREATED_DATE
#   5 STATUS

# without options the script shows an interactive menu
# with options (-h -f -t -l -R -n) it performs one read-only action

# paths
# script_dir is the folder that contains this script
# data_dir holds all data files
SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
DATA_DIR="$SCRIPT_DIR/data"
OPT_DATE=""
TODAY=""

# is_valid_date DATE
# returns 0 if date is written as YYYY-MM-DD and is a real calendar date
# date -u avoids problems in time zones where dst starts at midnight
is_valid_date() {
    local date_value="$1"
    [[ "$date_value" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    [ "$(date -u -d "$date_value" +%F 2>/dev/null)" = "$date_value" ]
}

# get_reference_date
# sets REF_DATE using the -t option, today variable, or system date
# an invalid date stops the script with an error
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



# usage
# displays command-line usage and available options
usage() {
    cat << EOF
Usage: ./taskman.sh [OPTIONS]

Options:
  -h          Display this help message
  -f DIR      Set the data directory
  -t DATE     Set the reference date (YYYY-MM-DD)
  -l TYPE     List tasks by type
  -R          Display reports
  -n          Generate notifications
EOF
}

# usage_error
# displays an error message and usage instructions
# exits with status 1
usage_error() {
    echo "Error: $1" >&2
    usage >&2
    exit 1
}

# init_data_dir
# creates the data directory and any missing data files
# existing files are left untouched
init_data_dir() {
    mkdir -p "$DATA_DIR" || return 1
    local file
    for file in projects.txt tasks.txt activity.log notifications.log counters.txt; do
        [ -f "$DATA_DIR/$file" ] || : > "$DATA_DIR/$file" || return 1
    done

    return 0
}

# safe_write TARGET_FILE
# writes new data to a temporary file inside DATA_DIR
# replaces the original only if writing succeeds
# data processing must succeed before calling this function
# use it like: safe_write "$DATA_DIR/tasks.txt" < "$temp_file"
safe_write() {
    local target_file="$1"
    local temp_file
    temp_file=$(mktemp "$DATA_DIR/.tmp.XXXXXX") || return 1
    if ! cat > "$temp_file"; then
        rm -f "$temp_file"
        return 1
    fi

    # mktemp creates files with mode 600, so copy the old permissions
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

# log_activity ACTION ID DETAILS
# adds a timestamped record of a successful operation to activity.log
# use it like: log_activity ADD_TASK T001 "Task added"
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
# kind is "project" or "task"
# reads counters.txt, increases the right counter, and saves both counters
# checks existing ids to avoid reusing an id
# use it like: new_id=$(next_id task)
next_id() {
    local kind="$1"
    local counter_file="$DATA_DIR/counters.txt"
    local last_project=0 last_task=0
    local max_project=0 max_task=0
    local key value id number
    local new_number prefix

    while IFS='=' read -r key value || [ -n "$key" ]; do
        case "$key" in
            LAST_PROJECT) last_project="$value" ;;
            LAST_TASK) last_task="$value" ;;
        esac
    done < "$counter_file"
    last_project="${last_project:-0}"
    last_task="${last_task:-0}"
    [[ "$last_project" =~ ^[0-9]+$ ]] || return 1
    [[ "$last_task" =~ ^[0-9]+$ ]] || return 1
    last_project=$((10#$last_project))
    last_task=$((10#$last_task))

    while IFS='|' read -r id _ || [ -n "$id" ]; do
        if [[ "$id" =~ ^P([0-9]+)$ ]]; then
            number=$((10#${BASH_REMATCH[1]}))
            (( number > max_project )) && max_project=$number
        fi
    done < "$DATA_DIR/projects.txt"
    while IFS='|' read -r id _ || [ -n "$id" ]; do
        if [[ "$id" =~ ^T([0-9]+)$ ]]; then
            number=$((10#${BASH_REMATCH[1]}))
            (( number > max_task )) && max_task=$number
        fi
    done < "$DATA_DIR/tasks.txt"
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

    printf 'LAST_PROJECT=%s\nLAST_TASK=%s\n' \
        "$last_project" "$last_task" | safe_write "$counter_file" || return 1
    printf '%s%03d\n' "$prefix" "$new_number"
}

# validate_input FIELD
# checks user input and asks again until a valid value is entered
# use it like: priority=$(validate_input priority)
validate_input() {
    local field="$1"
    local value
    local dep
    local found
    local id project_status
    local -a deps
    local -A seen
    while true; do
        if ! IFS= read -r -p "Enter $field: " value; then
            return 1
        fi

        case "$field" in
            title|project_name)
                if [[ -n "$value" &&
                      "$value" != *"|"* &&
                      "$value" =~ [^[:space:]] ]]; then
                    printf '%s\n' "$value"
                    return 0
                fi
                echo "Input must not be empty or contain |." >&2
                ;;

            category|owner)
                if [[ "$value" =~ ^[[:alpha:]]+$ ]]; then
                    printf '%s\n' "$value"
                    return 0
                fi
                echo "Enter one word, letters only." >&2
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
                found=0
                while IFS='|' read -r id _ _ _ project_status _ ||
                      [ -n "$id" ]; do
                    if [[ "$id" == "$value" && "$project_status" == "Active" ]]; then
                        found=1
                        break
                    fi
                done < "$DATA_DIR/projects.txt"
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
                    # the id must exist in tasks.txt
                    found=0
                    while IFS='|' read -r id _ || [ -n "$id" ]; do
                        if [[ "$id" == "$dep" ]]; then
                            found=1
                            break
                        fi
                    done < "$DATA_DIR/tasks.txt"
                    [[ "$found" == "1" ]] || break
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
# checks whether a task has unfinished dependencies
# returns 0 if blocked and 1 if not blocked
# displays the ids and statuses of blocking tasks
# use it like: is_blocked T003
is_blocked() {
    local task_id="$1"
    local id task_status task_deps dep blocked=1
    local -A status deps
    local -a dep_list

    while IFS='|' read -r id _ _ _ task_status _ _ task_deps _ ||
          [ -n "$id" ]; do
        [ -z "$id" ] && continue
        status["$id"]="$task_status"
        deps["$id"]="$task_deps"
    done < "$DATA_DIR/tasks.txt"

    [ -z "${status[$task_id]+yes}" ] && return 2
    [ "${status[$task_id]}" = "Completed" ] && return 1
    if [ -z "${deps[$task_id]}" ] || [ "${deps[$task_id]}" = "-" ]; then
        return 1
    fi

    IFS=',' read -r -a dep_list <<< "${deps[$task_id]}"
    for dep in "${dep_list[@]}"; do
        if [ -z "${status[$dep]+yes}" ]; then
            printf 'Blocking task: %s (Status: Missing)\n' "$dep"
            blocked=0
        elif [ "${status[$dep]}" != "Completed" ]; then
            printf 'Blocking task: %s (Status: %s)\n' "$dep" "${status[$dep]}"
            blocked=0
        fi
    done
    return "$blocked"
}


# list_tasks VIEW [PROJECT_FILTER] [STATUS_FILTER]
# displays tasks according to the selected view and optional filters
# tasks are sorted by priority, then due date
# supported views: all, overdue, today, week, blocked
# use it like: list_tasks all P001 Pending
list_tasks() {
    local view="$1"
    local project_filter="${2:-}"
    local status_filter="${3:-}"
    local id project_id title priority status due_date category
    local dependencies recurrence created_date completed_date
    local priority_order temp_file marker week_end
    local count=0

    case "$view" in
        all|overdue|today|week|blocked)
            ;;
        *)
            echo "Error: invalid list view '$view'." >&2
            return 2
            ;;
    esac

    week_end=$(date -u -d "$REF_DATE + 7 days" +%F) || return 1
    temp_file=$(mktemp "$DATA_DIR/.list.XXXXXX") || return 1

    while IFS='|' read -r id project_id title priority status due_date \
        category dependencies recurrence created_date completed_date ||
        [ -n "$id" ]; do

        [ -z "$id" ] && continue
        [[ -n "$project_filter" && "$project_id" != "$project_filter" ]] && continue
        [[ -n "$status_filter" && "${status,,}" != "${status_filter,,}" ]] && continue

        case "$view" in
            all)
                ;;
            overdue)
                [[ "$status" != "Completed" && -n "$due_date" && "$due_date" < "$REF_DATE" ]] || continue
                ;;
            today)
                [[ "$status" != "Completed" && "$due_date" == "$REF_DATE" ]] || continue
                ;;
            week)
                [[ "$status" != "Completed" && -n "$due_date" && "$due_date" > "$REF_DATE" && ! "$due_date" > "$week_end" ]] || continue
                ;;
            blocked)
                is_blocked "$id" >/dev/null 2>&1 || continue
                ;;
        esac

        case "${priority,,}" in
            high) priority_order=1 ;;
            medium) priority_order=2 ;;
            low) priority_order=3 ;;
            *) priority_order=4 ;;
        esac

        marker=""
        if [[ "$status" != "Completed" ]] && is_blocked "$id" >/dev/null 2>&1; then
            marker=" [BLOCKED]"
        fi

        printf '%s|%s|%s|%s|%s|%s|%s|%s\n' \
            "$priority_order" "${due_date:-9999-12-31}" \
            "$id" "$project_id" "$title$marker" "$priority" "$status" "$due_date" \
            >> "$temp_file" || { rm -f "$temp_file"; return 1; }

        ((count += 1))
    done < "$DATA_DIR/tasks.txt"

    printf '%-7s %-9s %-30s %-10s %-14s %-12s\n' \
        "ID" "Project" "Title" "Priority" "Status" "Due Date"

    if (( count == 0 )); then
        echo "No tasks found."
    else
        sort -t '|' -k1,1n -k2,2 "$temp_file" |
        while IFS='|' read -r priority_order due_date id project_id title priority status _; do
            printf '%-7s %-9s %-30s %-10s %-14s %-12s\n' \
                "$id" "$project_id" "$title" "$priority" "$status" "$due_date"
        done
    fi

    rm -f "$temp_file"
    return 0
}


# search_tasks
# searches tasks by title keyword, category, or priority
# search is case-insensitive and displays the number of matches
# use it like: search_tasks
search_tasks() {
    local search_type search_value
    local id project_id title priority status due_date category
    local dependencies recurrence created_date completed_date
    local value_lower field_lower count=0

    IFS= read -r -p "Search by (title/category/priority): " search_type || return 1
    search_type="${search_type,,}"

    case "$search_type" in
        title|category|priority)
            ;;
        *)
            echo "Invalid search type. Choose title, category, or priority." >&2
            return 1
            ;;
    esac

    IFS= read -r -p "Enter search value: " search_value || return 1

    if [[ -z "$search_value" ]]; then
        echo "Search value cannot be empty." >&2
        return 1
    fi

    value_lower="${search_value,,}"

    printf '%-7s %-9s %-30s %-10s %-14s %-12s\n' \
        "ID" "Project" "Title" "Priority" "Status" "Due Date"

    while IFS='|' read -r id project_id title priority status due_date \
        category dependencies recurrence created_date completed_date ||
        [ -n "$id" ]; do

        [ -z "$id" ] && continue

        case "$search_type" in
            title) field_lower="${title,,}" ;;
            category) field_lower="${category,,}" ;;
            priority) field_lower="${priority,,}" ;;
        esac

        if [[ "$field_lower" == *"$value_lower"* ]]; then
            printf '%-7s %-9s %-30s %-10s %-14s %-12s\n' \
                "$id" "$project_id" "$title" "$priority" "$status" "$due_date"
            ((count += 1))
        fi
    done < "$DATA_DIR/tasks.txt"

    echo "Matching tasks: $count"
    return 0
}

# deadline_view
# service 8: shows non-completed tasks grouped into Overdue, Due Today, and Next 7 Days
deadline_view() {
    local ref_sec week_sec
    local records

    if [ ! -f "$DATA_DIR/tasks.txt" ]; then
        echo "No tasks found."
        return 0
    fi

    ref_sec=$(date -u -d "$REF_DATE" +%s) || return 1
    week_sec=$(date -u -d "$REF_DATE + 7 days" +%s) || return 1

    # Output format per matched task: GROUP|DUE_DATE|DIFF_DAYS|ID|PROJECT_ID|PRIORITY|TITLE
    # GROUP: 1 = Overdue, 2 = Due Today, 3 = Next 7 Days
    records=$(awk -F'|' -v rsec="$ref_sec" -v wsec="$week_sec" '
        function to_sec(d,    cmd, line, out) {
            if (d !~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/) return -1
            cmd = "date -u -d \"" d "\" +%s"
            if ((cmd | getline line) <= 0) {
                close(cmd)
                return -1
            }
            close(cmd)
            return line + 0
        }
        NF >= 6 && $5 != "Completed" {
            dsec = to_sec($6)
            if (dsec < 0) next
            diff = int((dsec - rsec) / 86400)
            if (dsec < rsec) {
                printf "1|%s|%d|%s|%s|%s|%s\n", $6, -diff, $1, $2, $4, $3
            } else if (dsec == rsec) {
                printf "2|%s|0|%s|%s|%s|%s\n", $6, $1, $2, $4, $3
            } else if (dsec <= wsec) {
                printf "3|%s|%d|%s|%s|%s|%s\n", $6, diff, $1, $2, $4, $3
            }
        }
    ' "$DATA_DIR/tasks.txt" | sort -t'|' -k1,1n -k2,2 -k4,4)

    printf '\n=== Overdue ===\n'
    printf '%s\n' "$records" | awk -F'|' '$1 == 1 {
        printf "%-7s %-9s %-12s %-8s %s (%s day(s) overdue)\n", $4, $5, $2, $6, $7, $3
        c++
    } END { if (c == 0) print "None." }'

    printf '\n=== Due Today ===\n'
    printf '%s\n' "$records" | awk -F'|' '$1 == 2 {
        printf "%-7s %-9s %-12s %-8s %s\n", $4, $5, $2, $6, $7
        c++
    } END { if (c == 0) print "None." }'

    printf '\n=== Due in Next 7 Days ===\n'
    printf '%s\n' "$records" | awk -F'|' '$1 == 3 {
        printf "%-7s %-9s %-12s %-8s %s (%s day(s) left)\n", $4, $5, $2, $6, $7, $3
        c++
    } END { if (c == 0) print "None." }'
}


# can_complete TASK_ID
# checks whether all dependencies of a task are completed
# returns 0 if the task can be completed and 1 otherwise
# displays all unfinished dependencies and their statuses
# use it like: can_complete T003
can_complete() {
    local task_id="$1"
    local id task_status task_deps dep allowed=0
    local -A status deps
    local -a dep_list

    while IFS='|' read -r id _ _ _ task_status _ _ task_deps _ ||
          [ -n "$id" ]; do
        [ -z "$id" ] && continue
        status["$id"]="$task_status"
        deps["$id"]="$task_deps"
    done < "$DATA_DIR/tasks.txt"

    [ -z "${status[$task_id]+yes}" ] && return 2
    if [ -z "${deps[$task_id]}" ] || [ "${deps[$task_id]}" = "-" ]; then
        return 0
    fi

    IFS=',' read -r -a dep_list <<< "${deps[$task_id]}"
    for dep in "${dep_list[@]}"; do
        if [ -z "${status[$dep]+yes}" ]; then
            printf 'Cannot complete: %s (Status: Missing)\n' "$dep"
            allowed=1
        elif [ "${status[$dep]}" != "Completed" ]; then
            printf 'Cannot complete: %s (Status: %s)\n' "$dep" "${status[$dep]}"
            allowed=1
        fi
    done
    return "$allowed"
}

# can_delete TASK_ID
# checks whether another task depends on the given task
# returns 0 if the task can be deleted and 1 otherwise
# displays all dependent tasks and their statuses
# use it like: can_delete T001
can_delete() {
    local task_id="$1"
    local id title task_status task_deps dep found=0
    local -A status titles deps
    local -a order dep_list

    while IFS='|' read -r id _ title _ task_status _ _ task_deps _ ||
          [ -n "$id" ]; do
        [ -z "$id" ] && continue
        status["$id"]="$task_status"
        titles["$id"]="$title"
        deps["$id"]="$task_deps"
        order+=("$id")
    done < "$DATA_DIR/tasks.txt"

    [ -z "${status[$task_id]+yes}" ] && return 2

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
    return "$found"
}

# shift_due_date DATE RECURRENCE
# moves a due date forward by one recurrence period
# supports daily, weekly, monthly, and none
# adjusts monthly dates to the last valid day of the month
# use it like: shift_due_date 2026-01-31 monthly
shift_due_date() {
    local date_value="$1"
    local recurrence="${2,,}"
    local day next_month first_day last_day month_prefix

    is_valid_date "$date_value" || return 1
    case "$recurrence" in
        daily)
            date -u -d "$date_value + 1 day" +%F
            ;;

        weekly)
            date -u -d "$date_value + 7 days" +%F
            ;;

        monthly)
            day=$(date -u -d "$date_value" +%d) || return 1

            first_day=$(date -u -d "$date_value" +%Y-%m-01) || return 1

            next_month=$(date -u -d "$first_day + 1 month" +%F) || return 1

            last_day=$(date -u -d "$next_month + 1 month - 1 day" +%d) || return 1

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
# add_project
# service 1 (add): asks for a name and owner, creates the project with
# a new ID, status Active and today's reference date, then logs it
add_project() {
    local name owner new_id
    name=$(validate_input project_name) || return 1
    owner=$(validate_input owner) || return 1
    new_id=$(next_id project) || return 1

    # append the new line to projects.txt without risking the old data
    { cat "$DATA_DIR/projects.txt"
      printf '%s|%s|%s|%s|Active\n' "$new_id" "$name" "$owner" "$REF_DATE"
    } | safe_write "$DATA_DIR/projects.txt" || return 1

    log_activity ADD_PROJECT "$new_id" "\"$name\" created, owner $owner"
    echo "Project created with ID $new_id"
}

# list_projects
# service 1 (list): shows every project with its number of tasks
list_projects() {
    local id name owner created pstatus count

    if [ ! -s "$DATA_DIR/projects.txt" ]; then
        echo "No projects found."
        return 0
    fi

    printf '%-7s %-25s %-12s %-12s %-9s %s\n' \
        "ID" "Name" "Owner" "Created" "Status" "Tasks"

    while IFS='|' read -r id name owner created pstatus || [ -n "$id" ]; do
        [ -z "$id" ] && continue
        # count the lines in tasks.txt whose field 2 is this project
        count=$(awk -F'|' -v pid="$id" '$2 == pid {c++} END {print c+0}' \
            "$DATA_DIR/tasks.txt")
        printf '%-7s %-25s %-12s %-12s %-9s %s\n' \
            "$id" "$name" "$owner" "$created" "$pstatus" "$count"
    done < "$DATA_DIR/projects.txt"
}

# archive_project
# service 1 (archive): archives a project if all its tasks are
# completed (Rule 3.7), after asking for confirmation (default No)
archive_project() {
    local id name answer

    IFS= read -r -p "Project ID to archive: " id || return 1
    id="${id^^}"          # accept p001 as P001

    # can_archive_project prints the reason itself when it refuses
    can_archive_project "$id" || return 1

    name=$(awk -F'|' -v pid="$id" '$1 == pid {print $2}' "$DATA_DIR/projects.txt")

    IFS= read -r -p "Archive $id ($name)? (y/N): " answer || return 1
    if [[ "${answer,,}" != "y" ]]; then
        echo "Cancelled."
        return 0
    fi

    # set field 5 to Archived on the matching line, keep every other line
    awk -F'|' -v OFS='|' -v pid="$id" '$1 == pid {$5 = "Archived"} {print}' \
        "$DATA_DIR/projects.txt" | safe_write "$DATA_DIR/projects.txt" || return 1

    log_activity ARCHIVE_PROJECT "$id" "\"$name\" archived"
    echo "Project $id archived."
}

# manage_projects
# service 1: submenu for adding, listing and archiving projects
manage_projects() {
    local sub
    while true; do
        echo ""
        echo "--- Manage Projects ---"
        echo " 1) Add project"
        echo " 2) List projects"
        echo " 3) Archive project"
        echo " 0) Back"
        IFS= read -r -p "Choice: " sub || return 0
        case "$sub" in
            1) add_project ;;
            2) list_projects ;;
            3) archive_project ;;
            0) return 0 ;;
            *) echo "Invalid choice, try again." ;;
        esac
    done
}

# add_task
# service 2: reads every task field, validating each one (Rule 3.3),
# creates the task with a new ID and status Pending, and logs it.
# Nothing is written or logged unless every input was valid.
add_task() {
    local project_id title priority due_date category dependencies
    local recurrence new_id

    # the project is asked first, so a bad project fails early
    project_id=$(validate_input project_id) || return 1
    title=$(validate_input title) || return 1
    priority=$(validate_input priority) || return 1
    due_date=$(validate_input due_date) || return 1
    category=$(validate_input category) || return 1
    echo "Dependencies: enter task IDs like T001,T002 or - for none"
    dependencies=$(validate_input dependencies) || return 1
    recurrence=$(validate_input recurrence) || return 1

    new_id=$(next_id task) || return 1

    # a new task is Pending and not completed yet, so COMPLETED_DATE is -
    { cat "$DATA_DIR/tasks.txt"
      printf '%s|%s|%s|%s|Pending|%s|%s|%s|%s|%s|-\n' \
          "$new_id" "$project_id" "$title" "$priority" "$due_date" \
          "$category" "$dependencies" "$recurrence" "$REF_DATE"
    } | safe_write "$DATA_DIR/tasks.txt" || return 1

    log_activity ADD_TASK "$new_id" "\"$title\" added to $project_id"
    echo "Task created with ID $new_id"
}

# update_task
# service 3: changes the title, priority, due date or category of a task.
# Completed tasks are refused (Rule 3.6). Dependencies cannot be changed
# (Rule 3.4). The log entry shows the old and the new value.
update_task() {
    local task_id line task_status choice
    local field_num field_label validator old_value new_value

    IFS= read -r -p "Task ID to update: " task_id || return 1
    task_id="${task_id^^}"        # accept t001 as T001

    # fetch the whole line of this task; empty means the ID does not exist
    line=$(awk -F'|' -v id="$task_id" '$1 == id' "$DATA_DIR/tasks.txt")
    if [ -z "$line" ]; then
        echo "Error: task $task_id not found." >&2
        return 1
    fi

    task_status=$(cut -d'|' -f5 <<< "$line")
    if [ "$task_status" = "Completed" ]; then
        echo "Refused: $task_id is Completed and cannot be updated." >&2
        return 1
    fi

    echo "What do you want to change?"
    echo " 1) Title   2) Priority   3) Due date   4) Category"
    IFS= read -r -p "Choice: " choice || return 1
    case "$choice" in
        1) field_num=3; field_label="title";    validator="title" ;;
        2) field_num=4; field_label="priority"; validator="priority" ;;
        3) field_num=6; field_label="due date"; validator="date" ;;
        4) field_num=7; field_label="category"; validator="category" ;;
        *) echo "Invalid choice." >&2; return 1 ;;
    esac

    old_value=$(cut -d'|' -f"$field_num" <<< "$line")
    new_value=$(validate_input "$validator") || return 1

    # replace that one field on the matching line, keep all other lines.
    # ENVIRON is used instead of awk -v so backslashes in a title survive.
    NEW_VALUE="$new_value" awk -F'|' -v OFS='|' \
        -v id="$task_id" -v n="$field_num" \
        '$1 == id {$n = ENVIRON["NEW_VALUE"]} {print}' \
        "$DATA_DIR/tasks.txt" | safe_write "$DATA_DIR/tasks.txt" || return 1

    log_activity UPDATE "$task_id" "$field_label: \"$old_value\" -> \"$new_value\""
    echo "Task $task_id updated."
}

# change_status
# service 4: moves a task one step forward (Pending -> In-Progress ->
# Completed). Completing a task needs all its dependencies completed
# (Rule 3.4). Completing a recurring task also creates the next
# occurrence (Rule 3.5). Both changes go into tasks.txt in ONE safe write,
# and nothing is logged unless the write succeeded.
change_status() {
    local task_id line new_status
    local id project_id title priority cur_status due_date category
    local deps recurrence created completed
    local new_due="" new_id="" new_line=""

    IFS= read -r -p "Task ID: " task_id || return 1
    task_id="${task_id^^}"

    # fetch this task's line; empty means the ID does not exist
    line=$(awk -F'|' -v id="$task_id" '$1 == id' "$DATA_DIR/tasks.txt")
    if [ -z "$line" ]; then
        echo "Error: task $task_id not found." >&2
        return 1
    fi

    IFS='|' read -r id project_id title priority cur_status due_date \
        category deps recurrence created completed <<< "$line"

    if [ "$cur_status" = "Completed" ]; then
        echo "Refused: $task_id is Completed and cannot be changed." >&2
        return 1
    fi

    echo "Current status of $task_id: $cur_status"
    new_status=$(validate_input status) || return 1

    # status only moves forward, one step at a time (Rule 3.6)
    case "$cur_status:$new_status" in
        Pending:In-Progress|In-Progress:Completed)
            ;;
        Pending:Completed)
            echo "Refused: a task must be In-Progress before it is Completed." >&2
            return 1
            ;;
        *)
            echo "Refused: status can only move forward." >&2
            return 1
            ;;
    esac

    # completing needs every dependency completed; can_complete lists
    # the blocking tasks itself
    if [ "$new_status" = "Completed" ]; then
        if ! can_complete "$task_id"; then
            echo "Refused: finish the tasks listed above first." >&2
            return 1
        fi
    fi

    # recurring task: work out the next occurrence BEFORE writing anything.
    # the due date is computed first, so a failure does not use up an ID.
    if [ "$new_status" = "Completed" ] && [ "$recurrence" != "none" ]; then
        new_due=$(shift_due_date "$due_date" "$recurrence") || return 1
        new_id=$(next_id task) || return 1
        new_line=$(printf '%s|%s|%s|%s|Pending|%s|%s|-|%s|%s|-' \
            "$new_id" "$project_id" "$title" "$priority" "$new_due" \
            "$category" "$recurrence" "$REF_DATE")
    fi

    # one safe write: the updated task, then the new task if there is one
    {
        awk -F'|' -v OFS='|' -v id="$task_id" -v st="$new_status" \
            -v d="$REF_DATE" \
            '$1 == id {$5 = st; if (st == "Completed") $11 = d} {print}' \
            "$DATA_DIR/tasks.txt"
        [ -n "$new_line" ] && printf '%s\n' "$new_line"
    } | safe_write "$DATA_DIR/tasks.txt" || return 1

    log_activity STATUS "$task_id" "$cur_status -> $new_status"
    if [ -n "$new_id" ]; then
        log_activity RECUR "$new_id" "created from $task_id, due $new_due"
        echo "Next occurrence created: $new_id, due $new_due"
    fi
    echo "Task $task_id is now $new_status."
}

# delete_task
# service 5: deletes a task after confirmation (default No), unless
# another task depends on it (Rule 3.4). can_delete lists the
# dependent tasks itself when it refuses.
delete_task() {
    local task_id line title answer

    IFS= read -r -p "Task ID to delete: " task_id || return 1
    task_id="${task_id^^}"        # accept t001 as T001

    # fetch this task's line; empty means the ID does not exist
    line=$(awk -F'|' -v id="$task_id" '$1 == id' "$DATA_DIR/tasks.txt")
    if [ -z "$line" ]; then
        echo "Error: task $task_id not found." >&2
        return 1
    fi
    title=$(cut -d'|' -f3 <<< "$line")

    # refuse if any other task depends on this one
    if ! can_delete "$task_id"; then
        echo "Refused: the tasks listed above depend on $task_id." >&2
        return 1
    fi

    IFS= read -r -p "Delete $task_id (\"$title\")? (y/N): " answer || return 1
    if [[ "${answer,,}" != "y" ]]; then
        echo "Cancelled."
        return 0
    fi

    # keep every line except the one being deleted
    awk -F'|' -v id="$task_id" '$1 != id' "$DATA_DIR/tasks.txt" |
        safe_write "$DATA_DIR/tasks.txt" || return 1

    log_activity DELETE "$task_id" "\"$title\""
    echo "Task $task_id deleted."
}

# blocked_report
# service 9: for every blocked task, lists the dependencies that block
# it and their current status. is_blocked returns 0 when the task is
# blocked and prints one line per blocking dependency.
blocked_report() {
    local id title task_status blockers count=0

    echo "=== Blocked Tasks Report ($REF_DATE) ==="
    while IFS='|' read -r id _ title _ task_status _ || [ -n "$id" ]; do
        [ -z "$id" ] && continue
        [ "$task_status" = "Completed" ] && continue

        # the assignment succeeds only if is_blocked returned 0 (blocked)
        if blockers=$(is_blocked "$id"); then
            printf '%s  %s (%s)\n' "$id" "$title" "$task_status"
            printf '%s\n' "$blockers" | sed 's/^/    /'
            ((count += 1))
        fi
    done < "$DATA_DIR/tasks.txt"

    if [ "$count" -eq 0 ]; then
        echo "No blocked tasks."
    fi
}

# deadline_scan
# prints one line for every non-completed task that is overdue or due
# within the next 2 days (today counts as 0 days left):
#   KIND|ID|TITLE|PROJECT_ID|DAYS
# KIND is OVERDUE (DAYS = days overdue) or DUE-SOON (DAYS = days left).
# It only reads tasks.txt, so it is safe for notification mode.
deadline_scan() {
    local id project_id title task_status due_date days

    while IFS='|' read -r id project_id title _ task_status due_date _ ||
          [ -n "$id" ]; do
        [ -z "$id" ] && continue
        [ "$task_status" = "Completed" ] && continue

        # days from the reference date to the due date (negative = overdue)
        days=$(date_diff_days "$due_date" "$REF_DATE") || continue

        if (( days < 0 )); then
            printf 'OVERDUE|%s|%s|%s|%d\n' "$id" "$title" "$project_id" "$(( -days ))"
        elif (( days <= 2 )); then
            printf 'DUE-SOON|%s|%s|%s|%d\n' "$id" "$title" "$project_id" "$days"
        fi
    done < "$DATA_DIR/tasks.txt"
}

# run_notifications
# the -n action (used by cron): appends one line to notifications.log
# for every overdue or due-soon task, or a single OK line if there is
# nothing to report. It never changes the task data and writes nothing
# to activity.log (Section 5.2).
run_notifications() {
    local kind id title project_id days stamp count=0
    local log_file="$DATA_DIR/notifications.log"

    # the stamp uses the reference date, like the example in the PDF
    stamp="$REF_DATE $(date +%T)"

    # process substitution keeps the loop in the current shell,
    # so that count is still available after it
    while IFS='|' read -r kind id title project_id days; do
        case "$kind" in
            OVERDUE)
                printf '[%s] OVERDUE %s "%s" (%s) - %d day(s) overdue\n' \
                    "$stamp" "$id" "$title" "$project_id" "$days" >> "$log_file"
                ;;
            DUE-SOON)
                printf '[%s] DUE-SOON %s "%s" (%s) - due in %d day(s)\n' \
                    "$stamp" "$id" "$title" "$project_id" "$days" >> "$log_file"
                ;;
        esac
        ((count += 1))
    done < <(deadline_scan)

    if [ "$count" -eq 0 ]; then
        printf '[%s] OK - no overdue or upcoming tasks.\n' "$stamp" >> "$log_file"
    fi
    return 0
}

# show_startup_alert
# prints the one-line deadline alert before the menu is shown for the
# first time: the number of overdue tasks and of tasks due within the
# next 2 days. Prints nothing if both counts are zero.
show_startup_alert() {
    local scan overdue_count soon_count

    # run the scan once and count the two kinds of lines
    scan=$(deadline_scan)
    overdue_count=$(printf '%s\n' "$scan" | grep -c '^OVERDUE|')
    soon_count=$(printf '%s\n' "$scan" | grep -c '^DUE-SOON|')

    if (( overdue_count > 0 || soon_count > 0 )); then
        printf '*** %d task(s) OVERDUE, %d task(s) due within 2 days. Choose service 8 for details. ***\n' \
            "$overdue_count" "$soon_count"
    fi
}

# progress_report
# service 10 and the -R action: for each project prints the number of
# tasks, how many are Pending / In-Progress / Completed, the completion
# percentage, a 10-character progress bar, and the overdue count
# (non-completed tasks due before the reference date).
progress_report() {
    local id name counts
    local total pending in_progress completed overdue
    local percent filled bar

    echo "============= Project Progress Report ($REF_DATE) ============="

    if [ ! -s "$DATA_DIR/projects.txt" ]; then
        echo "No projects found."
        return 0
    fi

    while IFS='|' read -r id name _ _ _ || [ -n "$id" ]; do
        [ -z "$id" ] && continue

        # one awk pass over tasks.txt counts everything for this project;
        # variables that never got set print as 0 with %d
        counts=$(awk -F'|' -v pid="$id" -v ref="$REF_DATE" '
            $2 == pid {
                total++
                if ($5 == "Pending")          pending++
                else if ($5 == "In-Progress") in_progress++
                else if ($5 == "Completed")   completed++
                if ($5 != "Completed" && $6 < ref) overdue++
            }
            END { printf "%d %d %d %d %d\n", total, pending, in_progress, completed, overdue }
        ' "$DATA_DIR/tasks.txt")
        read -r total pending in_progress completed overdue <<< "$counts"

        # percentage and bar (a project with no tasks shows 0% and an empty bar)
        percent=0
        filled=0
        if (( total > 0 )); then
            percent=$(( completed * 100 / total ))
            filled=$(( completed * 10 / total ))
        fi
        bar="$(printf '%*s' "$filled" '' | tr ' ' '#')"
        bar+="$(printf '%*s' "$(( 10 - filled ))" '' | tr ' ' '-')"

        printf '%-5s %-22s [%s] %3d%% %d/%d done (Pending %d, In-Progress %d) Overdue: %d\n' \
            "$id" "$name" "$bar" "$percent" "$completed" "$total" \
            "$pending" "$in_progress" "$overdue"
    done < "$DATA_DIR/projects.txt"
}

# statistics_summary
# service 11: totals by status, priority and category, the overall
# completion percentage, the number of tasks completed in the last 7
# days, and how many completed tasks were on time or late.
# "Last 7 days" means COMPLETED_DATE from REF_DATE minus 7 days up to
# and including REF_DATE.
statistics_summary() {
    local week_start

    if [ ! -s "$DATA_DIR/tasks.txt" ]; then
        echo "No tasks found."
        return 0
    fi

    week_start=$(date -u -d "$REF_DATE - 7 days" +%F) || return 1

    awk -F'|' -v ref="$REF_DATE" -v week_start="$week_start" '
        NF >= 11 {
            total++
            status[$5]++
            priority[$4]++
            category[$7]++
            if ($5 == "Completed") {
                done++
                # dates are YYYY-MM-DD, so comparing them as text works
                if ($11 ~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/) {
                    if ($11 >= week_start && $11 <= ref) recent++
                    if ($11 <= $6) on_time++
                    else           late++
                }
            }
        }
        END {
            printf "=== Statistics Summary (%s) ===\n", ref
            printf "\nTotal tasks: %d\n", total

            printf "\nBy status:\n"
            printf "  %-12s %d\n", "Pending",     status["Pending"] + 0
            printf "  %-12s %d\n", "In-Progress", status["In-Progress"] + 0
            printf "  %-12s %d\n", "Completed",   status["Completed"] + 0

            printf "\nBy priority:\n"
            printf "  %-12s %d\n", "High",   priority["High"] + 0
            printf "  %-12s %d\n", "Medium", priority["Medium"] + 0
            printf "  %-12s %d\n", "Low",    priority["Low"] + 0

            printf "\nOverall completion: %d%% (%d of %d)\n", \
                (total > 0 ? int(done * 100 / total) : 0), done, total
            printf "Completed in the last 7 days: %d\n", recent + 0
            printf "Completed on time: %d\n", on_time + 0
            printf "Completed late: %d\n", late + 0

            # categories are free text, so sort them; flush first so the
            # lines above appear before the sorted ones
            printf "\nBy category:\n"
            fflush()
            for (c in category)
                printf "  %-12s %d\n", c, category[c] | "sort"
            close("sort")
        }
    ' "$DATA_DIR/tasks.txt"
}

# export_completed
# service 12: writes all Completed tasks, or only those of one project,
# to completed_<reference date>.txt in the data directory, sorted by
# completion date, with a header line holding the reference date and the
# number of tasks. tasks.txt is only read, never changed. If the report
# file already exists the user is asked before it is overwritten.
export_completed() {
    local project_id out_file rows count answer scope=""

    IFS= read -r -p "Project ID (press Enter for all projects): " project_id || return 1
    project_id="${project_id^^}"          # accept p001 as P001

    # a project ID that was typed must exist
    if [ -n "$project_id" ]; then
        if ! awk -F'|' -v pid="$project_id" '$1 == pid {found = 1} END {exit !found}' \
                "$DATA_DIR/projects.txt"; then
            echo "Error: project $project_id not found." >&2
            return 1
        fi
        scope=" - project $project_id"
    fi

    out_file="$DATA_DIR/completed_${REF_DATE}.txt"

    # ask before replacing an existing report (default No)
    if [ -e "$out_file" ]; then
        IFS= read -r -p "$(basename "$out_file") already exists. Overwrite? (y/N): " answer || return 1
        if [[ "${answer,,}" != "y" ]]; then
            echo "Cancelled."
            return 0
        fi
    fi

    # completed tasks (of the chosen project), sorted by field 11 (the
    # completion date), then by task ID for a stable order
    rows=$(awk -F'|' -v pid="$project_id" \
        '$5 == "Completed" && (pid == "" || $2 == pid)' "$DATA_DIR/tasks.txt" |
        sort -t'|' -k11,11 -k1,1)

    if [ -z "$rows" ]; then
        count=0
    else
        count=$(printf '%s\n' "$rows" | wc -l)
    fi

    {
        printf 'Completed tasks report - reference date %s - %d task(s)%s\n' \
            "$REF_DATE" "$count" "$scope"
        [ -n "$rows" ] && printf '%s\n' "$rows"
    } | safe_write "$out_file" || return 1

    echo "Exported $count completed task(s) to $out_file"
}

# activity_history
# service 13: shows the last N entries of activity.log, or every entry
# that belongs to a given project or task ID. Log lines look like:
#   [YYYY-MM-DD HH:MM:SS] ACTION ID - DETAILS
# Most task actions (STATUS, UPDATE, DELETE) only name the task, so a
# project's history is rebuilt from tasks.txt plus the ADD_TASK and RECUR
# lines of the log itself. This is read-only: nothing is changed or logged.
activity_history() {
    local log_file="$DATA_DIR/activity.log"
    local choice count id seed

    if [ ! -s "$log_file" ]; then
        echo "No activity recorded yet."
        return 0
    fi

    echo " 1) Last N entries"
    echo " 2) All entries for a project or task ID"
    IFS= read -r -p "Choice: " choice || return 1

    case "$choice" in
        1)
            IFS= read -r -p "How many entries? " count || return 1
            if [[ ! "$count" =~ ^[0-9]+$ ]] || (( 10#$count == 0 )); then
                echo "Error: enter a positive whole number." >&2
                return 1
            fi
            tail -n "$((10#$count))" "$log_file"
            ;;
        2)
            IFS= read -r -p "Project or task ID (e.g. P001 or T014): " id || return 1
            id="${id^^}"
            if [[ ! "$id" =~ ^[PT][0-9]{3,}$ ]]; then
                echo "Error: use an ID like P001 or T014." >&2
                return 1
            fi

            # tasks that currently belong to this project (empty for a task ID)
            seed=$(awk -F'|' -v pid="$id" '$2 == pid {print $1}' "$DATA_DIR/tasks.txt")

            awk -v id="$id" -v seed="$seed" '
                BEGIN {
                    n = split(seed, arr, "\n")
                    for (i = 1; i <= n; i++) if (arr[i] != "") mine[arr[i]] = 1
                    # the ID as a whole word, not as part of a longer number
                    re = "(^|[^A-Z0-9])" id "([^0-9]|$)"
                }
                {
                    action = $3; entry_id = $4

                    # learn which tasks belong to the project as we go
                    if (action == "ADD_TASK" && $0 ~ ("added to " id "([^0-9]|$)"))
                        mine[entry_id] = 1
                    if (action == "RECUR" && match($0, /created from T[0-9]+/)) {
                        src = substr($0, RSTART + 13, RLENGTH - 13)
                        if (src in mine) mine[entry_id] = 1
                    }

                    if (entry_id == id || (entry_id in mine) || $0 ~ re) {
                        print
                        found++
                    }
                }
                END { if (found == 0) print "No entries found for " id "." }
            ' "$log_file"
            ;;
        *)
            echo "Invalid choice." >&2
            return 1
            ;;
    esac
}

# main_menu
# shows the service menu in a loop and reads the user's choice
# choice 0 exits, invalid choices ask the user to try again
# services 1-13 are placeholders until their functions are written
main_menu() {
    local choice
    local action=""
    local list_view=""
    local cli_mode=0
    local OPTIND=1
    local project_filter=""
    local status_filter=""

    if [ "$#" -gt 0 ]; then
        cli_mode=1

        while getopts ":hf:t:l:Rn" opt; do
            case "$opt" in
                h)
                    if [ "$#" -ne 1 ]; then
                        echo "Error: -h must be used alone." >&2
                        return 1
                    fi

                    echo "Usage: ./taskman.sh [-f DIR] [-t DATE] ACTION"
                    echo "  -h          Show this help message"
                    echo "  -f DIR      Set data directory"
                    echo "  -t DATE     Set reference date"
                    echo "  -l VIEW     List tasks: all, overdue, today, week, blocked"
                    echo "  -R          Show project progress report"
                    echo "  -n          Run notification mode"
                    return 0
                    ;;
                f)
                    DATA_DIR="$OPTARG"
                    ;;
                t)
                    OPT_DATE="$OPTARG"
                    ;;
                l)
    if [ -n "$action" ]; then
        echo "Error: only one action is allowed." >&2
        return 1
    fi
    action="list"
    list_view="$OPTARG"
    ;;
                R)
                    if [ -n "$action" ]; then
                        echo "Error: only one action is allowed." >&2
                        return 1
                    fi
                    action="report"
                    ;;
                n)
                    if [ -n "$action" ]; then
                        echo "Error: only one action is allowed." >&2
                        return 1
                    fi
                    action="notify"
                    ;;
                :)
                    echo "Error: option -$OPTARG requires an argument." >&2
                    return 1
                    ;;
                \?)
                    echo "Error: unknown option -$OPTARG." >&2
                    return 1
                    ;;
            esac
        done

        shift $((OPTIND - 1))

        if [ "$#" -ne 0 ] || [ -z "$action" ]; then
            echo "Error: exactly one action is required." >&2
            return 1
        fi

        if [ "$action" = "list" ]; then
            case "$list_view" in
                all|overdue|today|week|blocked)
                    ;;
                *)
                    echo "Error: invalid list view '$list_view'." >&2
                    return 2
                    ;;
            esac
        fi
    fi

    get_reference_date || return $?

    init_data_dir || {
        echo "Error: could not initialize data directory." >&2
        return 1
    }



    if [ "$cli_mode" -eq 1 ]; then
        case "$action" in
            list)
                list_tasks "$list_view"
                return $?
                ;;
            report)
                progress_report
                return $?
                ;;
            notify)
                run_notifications
                return $?
                ;;
        esac
    fi


    show_startup_alert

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
            1)
                manage_projects
                ;;
            2)
                add_task
                ;;
            3)
                update_task
                ;;
            4)
                change_status
                ;;
            5)
                delete_task
                ;;
            6)
                IFS= read -r -p "Project ID (press Enter for all): " project_filter || break
                IFS= read -r -p "Status (Pending/In-Progress/Completed, or Enter for all): " status_filter || break
                list_tasks all "$project_filter" "$status_filter"
                ;;
            7)
                search_tasks
                ;;
	    8)
		deadline_view
		;;
		echo "Service $choice is not written yet"
		;;
            9)
                blocked_report
                ;;
            10)
                progress_report
                ;;
            11)
                statistics_summary
                ;;
            12)
                export_completed
                ;;
            13)
                activity_history
                ;;
            *)
                echo "Invalid choice, try again."
                ;;
        esac
    done
}

# date_diff_days TARGET_DATE REF_DATE
# prints (TARGET_DATE - REF_DATE) in whole days
date_diff_days() {
    local target_date="$1"
    local ref_date="$2"
    local target_sec ref_sec

    is_valid_date "$target_date" || return 1
    is_valid_date "$ref_date" || return 1

    target_sec=$(date -u -d "$target_date" +%s) || return 1
    ref_sec=$(date -u -d "$ref_date" +%s) || return 1

    printf '%d\n' $(( (target_sec - ref_sec) / 86400 ))
}

# can_archive_project PROJECT_ID
# returns 0 if project exists, is Active, and has no non-completed tasks
# returns 1 otherwise and prints a reason to stderr
can_archive_project() {
    local target_id="$1"
    local id name owner created_date pstatus
    local tid tpid title priority tstatus
    local found=0 has_open=0

    while IFS='|' read -r id name owner created_date pstatus || [ -n "$id" ]; do
        [ -z "$id" ] && continue
        if [ "$id" = "$target_id" ]; then
            found=1
            if [ "$pstatus" = "Archived" ]; then
                printf 'Error: project %s is already Archived.\n' "$target_id" >&2
                return 1
            fi
            break
        fi
    done < "$DATA_DIR/projects.txt"

    if [ "$found" -eq 0 ]; then
        printf 'Error: project %s not found.\n' "$target_id" >&2
        return 1
    fi

    while IFS='|' read -r tid tpid title priority tstatus _ || [ -n "$tid" ]; do
        [ -z "$tid" ] && continue
        if [ "$tpid" = "$target_id" ] && [ "$tstatus" != "Completed" ]; then
            printf 'Refused: project %s has non-completed task %s (%s).\n' \
                "$target_id" "$tid" "$tstatus" >&2
            has_open=1
        fi
    done < "$DATA_DIR/tasks.txt"

    [ "$has_open" -eq 0 ]
}

main_menu "$@"
