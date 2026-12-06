#!/bin/bash

# taskman.sh - Task & Project Manager (ENCS3130 Linux Lab project)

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
# SCRIPT_DIR is the folder that contains this script. Using it instead
# of "./" keeps the script working under cron, which starts jobs from
# the home folder with a minimal environment.
# DATA_DIR holds all data files 
SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
DATA_DIR="$SCRIPT_DIR/data"
OPT_DATE=""    # reference date from the -t option (empty if not given)

# is_valid_date DATE
# Returns 0 (true) if DATE is written YYYY-MM-DD and is a real calender
# date, otherwise returns 1 (false). 
is_valid_date() {
    local date_value="$1"

    # Part 1: the format must be 4 digits, dash, 2 digits, dash, 2 digits
    [[ "$date_value" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1

    # Part 2: date must accept it and print the same value back
    [ "$(date -d "$date_value" +%F 2>/dev/null)" = "$date_value" ]
}

# get_reference_date
# Sets the global REF_DATE ("today" for the whole script), choosing in
# order: the -t option (stored in OPT_DATE), the TODAY environment
# variable, then the real date. An invalid date stops the script with
# an error on stderr and exit code 2.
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
# Creates the data directory and any missing data file (empty) on the
# first run. Existing files are left untouched, so no data is lost.

init_data_dir() {
    mkdir -p "$DATA_DIR"
    for file in projects.txt tasks.txt activity.log notifications.log counters.txt; do
        [ -f "$DATA_DIR/$file" ] || : > "$DATA_DIR/$file"
    done
}

# next_id KIND
# KIND is "project" or "task". Reads counters.txt (a missing or empty
# value counts as 0), adds one to the right counter, saves both
# counters, and prints the new ID, e.g. T017 or P004.
# Use it like:  new_id=$(next_id task)
next_id() {
    local kind="$1"
    local counter_file="$DATA_DIR/counters.txt"
    local last_project last_task tmp_file new_number prefix

    # Read the current counters; "|| true" is not needed because grep's
    # failure inside $( ) just leaves the variable empty
    last_project="$(grep '^LAST_PROJECT=' "$counter_file" | cut -d= -f2)"
    last_task="$(grep '^LAST_TASK=' "$counter_file" | cut -d= -f2)"
    last_project="${last_project:-0}"
    last_task="${last_task:-0}"

    # Increase the counter that was asked for
    case "$kind" in
        project)
            last_project=$((10#$last_project + 1))
            new_number="$last_project"
            prefix="P"
            ;;
        task)
            last_task=$((10#$last_task + 1))
            new_number="$last_task"
            prefix="T"
            ;;
        *)
            echo "next_id: unknown kind '$kind'" >&2
            return 1
            ;;
    esac

    # Save both counters safely: temp file in the data dir, then mv
    tmp_file="$(mktemp "$DATA_DIR/.tmp.XXXXXX")"
    printf 'LAST_PROJECT=%s\nLAST_TASK=%s\n' "$last_project" "$last_task" > "$tmp_file"
    mv "$tmp_file" "$counter_file"

    # Print the ID, zero-padded to 3 digits
    printf '%s%03d\n' "$prefix" "$new_number"
}

# main_menu
# Shows the service menu in a loop and reads the user's choice.
# Choice 0 exits; any invalid choice prints a message and asks again.
# Services 1-13 are placeholders until their functions are written.

main_menu() {
    while true; do
        echo "		 Task & Project Manager"
        echo " 1) Manage Projects     8) Deadline View"
        echo " 2) Add Task            9) Blocked Tasks Report"
        echo " 3) Update Task        10) Project Progress Report"
        echo " 4) Change Task Status 11) Statistics Summary"
        echo " 5) Delete Task        12) Export Completed Tasks"
        echo " 6) List Tasks         13) Activity History"
        echo " 7) Search Tasks        0) Exit"
        IFS= read -r -p "Choice: " choice
        case "$choice" in
            0) echo "Goodbye."; break ;;
            [1-9]|1[0-3]) echo "Service $choice is not written yet." ;;
            *) echo "Invalid choice, try again." ;;
        esac
    done
}

get_reference_date
init_data_dir
main_menu
