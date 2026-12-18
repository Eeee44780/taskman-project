# Task & Project Manager

### ENCS3130 --- Linux Laboratory \| Bash Shell Scripting Project

**Prepared by:** Eman Zayed and Sara Abdou

## 1. Project Idea and Aim

The aim of this project is to develop a simple Task & Project Management
System that helps users organize their projects and manage their tasks
in one place.

The system allows users to create projects, add tasks, set priorities
and deadlines, track progress, and organize tasks based on their
dependencies. It also helps users identify overdue tasks, manage
recurring tasks, and generate reports to monitor project progress.

Our goal is to make project management easier, more organized, and help
users keep track of their work without missing important tasks or
deadlines.

## 2. Project Files and Data Organization

``` text
taskman-project/
├── taskman.sh
├── README.md
├── README.txt
├── crontab.txt
└── data/
    ├── projects.txt
    ├── tasks.txt
    ├── counters.txt
    ├── activity.log
    └── notifications.log
```

The script finds the directory that contains `taskman.sh` and uses the
`data` folder beside it by default. This is important because Cron may
start a command from a different working directory.

### 3.1 `projects.txt`

Each project is stored in one line with five fields:

  Field   Meaning
  ------- --------------------------------
  1       Project ID, e.g. `P001`
  2       Project name
  3       Owner
  4       Creation date
  5       Status: `Active` or `Archived`

Example:

``` text
P001|Cookie Recipe Development|Sara|2026-12-01|Active
```

### 3.2 `tasks.txt`

Each task is stored in one line with eleven fields:

  Field   Meaning
  ------- -----------------------------------------------------
  1       Task ID
  2       Project ID
  3       Task title
  4       Priority: `High`, `Medium`, or `Low`
  5       Status: `Pending`, `In-Progress`, or `Completed`
  6       Due date
  7       Category
  8       Dependency IDs separated by commas, or `-`
  9       Recurrence: `none`, `daily`, `weekly`, or `monthly`
  10      Creation date
  11      Completion date, or `-` if not completed

Example:

``` text
T001|P001|Prepare chocolate cookie dough|High|Pending|2026-12-20|Baking|-|none|2026-12-10|-
```

### 3.3 Other data files

-   **`counters.txt`:** stores the last generated project and task
    numbers. It helps us avoid reusing IDs.
-   **`activity.log`:** stores a timestamped record after a successful
    change.
-   **`notifications.log`:** stores deadline messages produced by
    notification mode. It is separate from the activity log.

## 3. How We Organized the Code

We divided the program into functions because each function has one main
responsibility. This makes the code easier to read, test, and update.
Some functions are called directly from the menu. Other functions are
helpers used by several services.

The main groups are:

1.  Date and setup functions.
2.  Input validation and rule-checking functions.
3.  Project management functions.
4.  Task management functions.
5.  Listing and report functions.
6.  Notification functions.
7.  The main controller.

## 4. Function-by-Function Explanation

The explanations below follow the 35 functions in our current
`taskman.sh` source file. Code blocks use Bash syntax highlighting so
commands and keywords appear in different colors when viewed on GitHub
or in a Markdown editor.

### A. Date and command-line support

#### 1. `is_valid_date()`

**Purpose:** Check that a date is written in `YYYY-MM-DD` format and is
a real calendar date.

**How it works:** First, a regular expression checks the date format.
Then the Linux `date` command tries to parse it and format it again. If
the formatted result is the same as the input, the date is valid. This
also rejects dates such as February 30.

``` bash
[[ "$date_value" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]
date -u -d "$date_value" +%F
```

**Connections:** Used by `get_reference_date()`, `validate_input()`,
`shift_due_date()`, and `date_diff_days()`.

#### 2. `get_reference_date()`

**Purpose:** Choose the date used by deadline calculations and reports.

**How it works:** The function checks the `-t` option first. If it was
not supplied, it checks the `TODAY` environment variable. If neither is
set, it uses the system date. It validates the selected value and stores
it in `REF_DATE`.

``` bash
local candidate="${OPT_DATE:-${TODAY:-$(date +%F)}}"
is_valid_date "$candidate"
REF_DATE="$candidate"
```

**Connections:** Called by `main_menu()` before running a service. Many
deadline and report functions use `REF_DATE`.

#### 3. `usage()`

**Purpose:** Display the available command-line options.

**How it works:** It uses a here-document (`cat << EOF`) to print a
multi-line help message.

``` bash
cat << EOF
Usage: ./taskman.sh [OPTIONS]
Options:
  -h          Display help
  -f DIR      Set the data directory
  -t DATE     Set the reference date
  -l TYPE     List tasks
  -R          Display reports
  -n          Generate notifications
EOF
```

**Connections:** Used by `usage_error()`.

#### 4. `usage_error()`

**Purpose:** Display a command-line error and the correct usage
instructions.

**How it works:** It prints the error to standard error (`>&2`), calls
`usage()`, and exits with status `1`.

``` bash
echo "Error: $1" >&2
usage >&2
exit 1
```

**Connections:** It is a general error helper. In the current
`main_menu()` implementation, some option errors are printed directly
instead of calling this function.

#### 5. `date_diff_days()`

**Purpose:** Calculate how many days are between a task's due date and
the reference date.

**How it works:** It validates both dates, converts them to Unix
timestamps (seconds), subtracts the reference timestamp from the target
timestamp, and divides by `86400` seconds per day. A negative result
means the due date has passed.

``` bash
target_sec=$(date -u -d "$target_date" +%s)
ref_sec=$(date -u -d "$ref_date" +%s)
printf '%d\n' $(( (target_sec - ref_sec) / 86400 ))
```

**Connections:** Used by `deadline_scan()`.

### B. Data setup, safe writing, logging, and IDs

#### 6. `init_data_dir()`

**Purpose:** Make sure the data directory and all required files exist.

**How it works:** It creates the directory using `mkdir -p`, then checks
each required file. A missing file is created empty. Existing files are
not overwritten.

``` bash
mkdir -p "$DATA_DIR"
[ -f "$DATA_DIR/$file" ] || : > "$DATA_DIR/$file"
```

**Connections:** Called by `main_menu()` during startup.

#### 7. `safe_write()`

**Purpose:** Reduce the risk of corrupting a data file when replacing
its contents.

**How it works:** It creates a temporary file inside `DATA_DIR` using
`mktemp`. The new content is written to that file. Then it keeps the old
file permissions when possible and uses `mv` to replace the original
only after writing succeeds. If writing or moving fails, it removes the
temporary file and returns an error.

``` bash
temp_file=$(mktemp "$DATA_DIR/.tmp.XXXXXX")
cat > "$temp_file"
mv -f -- "$temp_file" "$target_file"
```

**Connections:** Used by `next_id()`, `add_project()`,
`archive_project()`, `add_task()`, `update_task()`, `change_status()`,
`delete_task()`, and `export_completed()`.

#### 8. `log_activity()`

**Purpose:** Keep a history of successful changes.

**How it works:** It gets the current timestamp and appends a formatted
line to `activity.log`. The line contains the time, action, record ID,
and details. `>>` appends without deleting previous records.

``` bash
timestamp=$(date '+%Y-%m-%d %H:%M:%S')
printf '[%s] %s %s - %s\n' \
    "$timestamp" "$action" "$id" "$details" \
    >> "$DATA_DIR/activity.log"
```

**Connections:** Called by `add_project()`, `archive_project()`,
`add_task()`, `update_task()`, `change_status()`, and `delete_task()`.

#### 9. `next_id()`

**Purpose:** Generate a unique ID for a new project or task.

**How it works:** It reads `counters.txt`, scans the existing project
and task files to find the largest IDs already used, and compares those
numbers with the saved counters. It increases the correct counter, saves
the counters using `safe_write()`, and prints an ID such as `P004` or
`T032`.

``` bash
while IFS='=' read -r key value; do
    case "$key" in
        LAST_PROJECT) last_project="$value" ;;
        LAST_TASK) last_task="$value" ;;
    esac
done < "$counter_file"

printf '%s%03d\n' "$prefix" "$new_number"
```

`%03d` formats the number with at least three digits.

**Connections:** Used by `add_project()`, `add_task()`, and
`change_status()` when a recurring task creates its next occurrence. It
uses `safe_write()` to save the counters.

### C. Input validation and business rules

#### 10. `validate_input()`

**Purpose:** Check user input before saving it.

**How it works:** A `while true` loop keeps asking until the value is
valid. A `case` statement selects the validation rule for the requested
field. For example, priority must be High, Medium, or Low; status must
be Pending, In-Progress, or Completed; and a project ID must belong to
an active project. Dependencies must be existing task IDs, separated by
commas, or `-`. Repeated dependency IDs are rejected.

``` bash
while true; do
    IFS= read -r -p "Enter $field: " value
    case "$field" in
        priority)
            case "${value,,}" in
                high) echo "High"; return 0 ;;
                medium) echo "Medium"; return 0 ;;
                low) echo "Low"; return 0 ;;
            esac
            ;;
    esac
done
```

`IFS= read -r` reads the full line without splitting it at spaces or
interpreting backslashes. `${value,,}` changes the value to lowercase
for checking.

**Connections:** Used by `add_project()`, `add_task()`, `update_task()`,
and `change_status()`.

#### 11. `is_blocked()`

**Purpose:** Check whether a task is waiting for another task to finish.

**How it works:** It reads task statuses and dependency lists into
associative arrays. It then checks each dependency of the selected task.
If a dependency is missing or is not Completed, the task is blocked and
the function prints the blocking task and its status.

``` bash
local -A status deps
status["$id"]="$task_status"
deps["$id"]="$task_deps"
```

An associative array stores a value using a text key, such as a task ID.

**Connections:** Used by `list_tasks()` to mark blocked tasks and by
`blocked_report()` to explain what is blocking them.

#### 12. `can_complete()`

**Purpose:** Make sure all dependencies are completed before a task can
be completed.

**How it works:** It reads the task information into associative arrays,
gets the selected task's dependency list, and checks every dependency.
If one is missing or unfinished, it prints the reason and returns a
non-zero status. If all dependencies are completed, it returns `0`.

``` bash
if [ "${status[$dep]}" != "Completed" ]; then
    printf 'Cannot complete: %s\n' "$dep"
    allowed=1
fi
return "$allowed"
```

**Connections:** Called by `change_status()` before a task moves to
Completed.

#### 13. `can_delete()`

**Purpose:** Prevent deleting a task that other tasks depend on.

**How it works:** It reads all tasks and stores their dependency lists.
Then it checks every task to see whether its dependency list contains
the task we want to delete. If another task depends on it, the function
displays that task and prevents deletion.

``` bash
for id in "${order[@]}"; do
    IFS=',' read -r -a dep_list <<< "${deps[$id]}"
    for dep in "${dep_list[@]}"; do
        if [ "$dep" = "$task_id" ]; then
            found=1
        fi
    done
done
```

**Connections:** Called by `delete_task()` before the deletion
confirmation.

#### 14. `shift_due_date()`

**Purpose:** Calculate the next due date for a recurring task.

**How it works:** Daily recurrence adds one day, weekly adds seven days,
and monthly moves to the next month. For monthly recurrence, the
function finds the last valid day of the next month. For example,
January 31 moves to February 28 or 29.

``` bash
case "$recurrence" in
    daily)  date -u -d "$date_value + 1 day" +%F ;;
    weekly) date -u -d "$date_value + 7 days" +%F ;;
    monthly)
        # Find the last valid day of the next month
        ;;
esac
```

**Connections:** Called by `change_status()` when a recurring task is
completed.

#### 15. `can_archive_project()`

**Purpose:** Check whether a project is allowed to be archived.

**How it works:** It checks that the project exists and is not already
archived. Then it scans the tasks file. If the project has any task
whose status is not Completed, it prints a reason and refuses the
operation.

**Connections:** Called by `archive_project()` before asking the user to
confirm.

### D. Project management functions

#### 16. `add_project()`

**Purpose:** Create a new project.

**How it works:** It asks for the project name and owner using
`validate_input()`. It gets a new ID using `next_id()`, then adds a
project record with Active status and the reference date. It saves the
file using `safe_write()` and records the operation using
`log_activity()`.

**Connections:** Uses `validate_input()`, `next_id()`, `safe_write()`,
and `log_activity()`.

#### 17. `list_projects()`

**Purpose:** Display all projects and the number of tasks in each one.

**How it works:** It reads `projects.txt` one line at a time. For each
project, it uses `awk` to count task records whose second field matches
the project ID. It then prints the project information in aligned
columns.

``` bash
while IFS='|' read -r id name owner created pstatus; do
    count=$(awk -F'|' -v pid="$id" '$2 == pid {c++} END {print c+0}' \
        "$DATA_DIR/tasks.txt")
done < "$DATA_DIR/projects.txt"
```

**Connections:** Called by `manage_projects()`.

#### 18. `archive_project()`

**Purpose:** Archive a project that has no unfinished tasks.

**How it works:** It asks for a project ID and converts it to uppercase.
It calls `can_archive_project()` to check the rule. If archiving is
allowed, it asks for confirmation; the default is No. If the user
confirms, `awk` changes the project status to Archived, `safe_write()`
saves the file, and `log_activity()` records the action.

**Connections:** Uses `can_archive_project()`, `safe_write()`, and
`log_activity()`. Called by `manage_projects()`.

#### 19. `manage_projects()`

**Purpose:** Provide a submenu for project operations.

**How it works:** It displays Add Project, List Projects, and Archive
Project. A `while` loop keeps the submenu open until the user chooses
Back. A `case` statement calls the selected function.

**Connections:** Called by `main_menu()`. It calls `add_project()`,
`list_projects()`, and `archive_project()`.

### E. Task management functions

#### 20. `add_task()`

**Purpose:** Create a new task inside an active project.

**How it works:** It asks for the project ID, title, priority, due date,
category, dependencies, and recurrence. It validates each value before
saving anything. Then it generates a task ID and creates a Pending task
with the reference date as its creation date and `-` as its completion
date. It saves the task and logs the operation.

**Connections:** Uses `validate_input()`, `next_id()`, `safe_write()`,
and `log_activity()`.

#### 21. `update_task()`

**Purpose:** Change the details of an existing task.

**How it works:** It finds the task using `awk` and refuses to update it
if its status is Completed. The user can change the title, priority, due
date, or category. The new value is validated, then `awk` replaces only
the selected field and keeps the other fields. The function records the
old and new values in the activity log.

Dependencies are not editable here because the project rules set them
when the task is created.

**Connections:** Uses `validate_input()`, `safe_write()`, and
`log_activity()`.

#### 22. `change_status()`

**Purpose:** Move a task through its progress stages.

**How it works:** It finds the task and reads its fields. The allowed
order is Pending → In-Progress → Completed. It refuses a direct move
from Pending to Completed and refuses changes to a task that is already
Completed.

Before completion, it calls `can_complete()` to check dependencies. If
the task is recurring, it calculates the next due date with
`shift_due_date()` and generates a new ID with `next_id()`. It writes
the completed task and the next occurrence in one `safe_write()`
operation. It then logs the status change and, if recurring, the new
occurrence.

**Connections:** Uses `validate_input()`, `can_complete()`,
`shift_due_date()`, `next_id()`, `safe_write()`, and `log_activity()`.

#### 23. `delete_task()`

**Purpose:** Delete a task that is no longer needed.

**How it works:** It finds the task and gets its title. It calls
`can_delete()` to check whether another task depends on it. If deletion
is allowed, it asks for confirmation, with No as the default. If the
user confirms, `awk` keeps every line except the selected task. The new
file is saved safely and the deletion is logged.

**Connections:** Uses `can_delete()`, `safe_write()`, and
`log_activity()`.

### F. Listing, search, and reports

#### 24. `list_tasks()`

**Purpose:** Display tasks with optional filters.

**How it works:** It can display all tasks or filter by project and
status. It also supports the views `all`, `overdue`, `today`, `week`,
and `blocked`. It checks whether each task is blocked and adds a
`[BLOCKED]` marker. Matching records are written to a temporary file and
sorted by priority, then due date.

``` bash
sort -t '|' -k1,1n -k2,2 "$temp_file"
```

**Connections:** Uses `is_blocked()`. Called by menu service 6 and
command-line option `-l`.

#### 25. `search_tasks()`

**Purpose:** Find tasks by title, category, or priority.

**How it works:** It asks for the search type and value. It converts the
value and selected field to lowercase, then checks whether the field
contains the search text. It displays the matching tasks and the number
of matches.

``` bash
value_lower="${search_value,,}"
if [[ "$field_lower" == *"$value_lower"* ]]; then
    ...
fi
```

**Connections:** Called by `main_menu()` for menu service 7.

#### 26. `deadline_view()`

**Purpose:** Show overdue tasks, tasks due today, and tasks due in the
next seven days.

**How it works:** It converts the reference date and the date seven days
later to timestamps. It uses `awk` to read non-completed tasks, convert
due dates to seconds, and place tasks into three groups. It sorts and
displays each group separately.

**Connections:** Called by `main_menu()` for menu service 8.

#### 27. `blocked_report()`

**Purpose:** Explain which dependencies are blocking tasks.

**How it works:** It reads every non-completed task and calls
`is_blocked()`. If a task is blocked, it displays the task and the IDs
and statuses of the dependencies that prevent it from progressing.

**Connections:** Uses `is_blocked()` and is called by menu service 9.

#### 28. `progress_report()`

**Purpose:** Show how much work is completed in each project.

**How it works:** It reads the project list. For each project, one `awk`
pass counts total tasks, Pending tasks, In-Progress tasks, Completed
tasks, and overdue tasks. It calculates the completion percentage and
displays a ten-character progress bar.

``` bash
percent=$(( completed * 100 / total ))
filled=$(( completed * 10 / total ))
```

**Connections:** Called by menu service 10 and command-line option `-R`.

#### 29. `statistics_summary()`

**Purpose:** Display general statistics about all tasks.

**How it works:** It uses `awk` to count tasks by status, priority, and
category. It also calculates the overall completion percentage, tasks
completed during the last seven days, and completed tasks that were on
time or late by comparing completion dates with due dates.

**Connections:** Called by menu service 11.

#### 30. `export_completed()`

**Purpose:** Create a separate report containing completed tasks.

**How it works:** It asks for a project ID or allows all projects. It
selects completed tasks, sorts them by completion date and task ID, and
writes them to `completed_YYYY-MM-DD.txt`. The report includes a header
with the reference date and number of tasks. If the file already exists,
it asks before overwriting.

**Connections:** Uses `safe_write()` and is called by menu service 12.

#### 31. `activity_history()`

**Purpose:** Display recent activity or activity related to one project
or task.

**How it works:** It checks whether `activity.log` has records. The user
can display the last N entries using `tail`, or search for entries
related to a project or task ID. For a project, the function also uses
task records and ADD_TASK/RECUR log entries to identify related tasks.

**Connections:** Reads `activity.log` and `tasks.txt`. Called by menu
service 13.

### G. Notifications and startup alert

#### 32. `deadline_scan()`

**Purpose:** Find non-completed tasks that are overdue or due within the
next two days.

**How it works:** It reads tasks, skips completed tasks, and calculates
the number of days between each due date and `REF_DATE` using
`date_diff_days()`. It prints a structured record for each matching
task.

**Connections:** Uses `date_diff_days()`. Called by
`run_notifications()` and `show_startup_alert()`.

#### 33. `run_notifications()`

**Purpose:** Generate deadline notification records without opening the
menu.

**How it works:** It reads the results of `deadline_scan()` using
process substitution. For every overdue or due-soon task, it appends a
formatted line to `notifications.log`. If there are no matching tasks,
it appends one OK line. It does not change `tasks.txt`, `projects.txt`,
or `activity.log`.

``` bash
while IFS='|' read -r kind id title project_id days; do
    ...
done < <(deadline_scan)
```

**Connections:** Uses `deadline_scan()` and is called by `main_menu()`
when `-n` is selected. Cron can run the same command automatically.

#### 34. `show_startup_alert()`

**Purpose:** Warn the user when opening the interactive menu if
deadlines need attention.

**How it works:** It gets the output of `deadline_scan()`, uses `awk` to
count overdue and due-soon tasks, and prints one alert if either count
is greater than zero. If both counts are zero, it prints nothing.

**Connections:** Uses `deadline_scan()` and is called by `main_menu()`
before the menu is displayed.

### H. Main controller

#### 35. `main_menu()`

**Purpose:** Control the whole program and decide which action should
run.

**How it works:** It first checks whether command-line arguments were
supplied. If so, it uses `getopts` to read options such as `-h`, `-f`,
`-t`, `-l`, `-R`, and `-n`. It checks that exactly one action was
selected. Then it gets the reference date and initializes the data
directory.

If command-line mode was selected, it calls the requested action and
returns. Otherwise, it displays the startup alert and enters the
interactive menu. A `while` loop keeps the menu open, and a `case`
statement calls the selected service.

``` bash
while getopts ":hf:t:l:Rn" opt; do
    case "$opt" in
        h) ... ;;
        f) DATA_DIR="$OPTARG" ;;
        t) OPT_DATE="$OPTARG" ;;
        l) ... ;;
        R) ... ;;
        n) ... ;;
    esac
done
```

**Connections:** It coordinates the menu and command-line services. At
the end of the script, it is started with:

``` bash
main_menu "$@"
```

`"$@"` passes all arguments given to the script into the main function.

## 5. How the Functions Connect

The functions work together. Menu services call the main operations, and
those operations reuse helper functions for validation, IDs, file
writing, and logging.

### 6.1 Program startup

``` text
taskman.sh starts
       |
       v
  main_menu "$@"
       |
       +----> get_reference_date()
       |              |
       |              +----> is_valid_date()
       |
       +----> init_data_dir()
       |
       +----> Command-line action OR interactive menu
```

### 6.2 Adding a task

``` text
User chooses Add Task
       |
       v
    add_task()
       |
       +----> validate_input()
       |
       +----> next_id()
       |          |
       |          +----> safe_write()  (save counters)
       |
       +----> safe_write()      (save task)
       |
       +----> log_activity()
```

### 6.3 Completing a task

``` text
User chooses Change Task Status
       |
       v
  change_status()
       |
       +----> validate_input()
       +----> Check allowed status transition
       +----> can_complete()
       |
       +----> If recurring:
       |          +----> shift_due_date()
       |          +----> next_id()
       |
       +----> safe_write()      (completed task + next occurrence)
       +----> log_activity()    (STATUS and possibly RECUR)
```

### 6.4 Dependency rules

``` text
                 tasks.txt
                     |
          +----------+----------+
          |          |          |
          v          v          v
     is_blocked() can_complete() can_delete()
          |          |          |
          v          v          v
     list_tasks() change_status() delete_task()
     blocked_report()
```

### 6.5 Notifications and Cron

``` text
Cron schedule (08:00 every day)
              |
              v
      taskman.sh -n
              |
              v
         main_menu()
              |
              v
     run_notifications()
              |
              v
       deadline_scan()
              |
              v
       date_diff_days()
              |
              v
      notifications.log
```

Cron only starts the command at the scheduled time. The Bash functions
perform the deadline checking and write the notification records.

## 6. Interactive Menu Services

    Menu choice Service                   Function
  ------------- ------------------------- ------------------------
              1 Manage Projects           `manage_projects()`
              2 Add Task                  `add_task()`
              3 Update Task               `update_task()`
              4 Change Task Status        `change_status()`
              5 Delete Task               `delete_task()`
              6 List Tasks                `list_tasks()`
              7 Search Tasks              `search_tasks()`
              8 Deadline View             `deadline_view()`
              9 Blocked Tasks Report      `blocked_report()`
             10 Project Progress Report   `progress_report()`
             11 Statistics Summary        `statistics_summary()`
             12 Export Completed Tasks    `export_completed()`
             13 Activity History          `activity_history()`
              0 Exit                      Leaves the menu loop

The Manage Projects submenu has choices for adding, listing, and
archiving projects.

## 7. Command-Line Options

The script can run without showing the interactive menu:

``` bash
# Display help
./taskman.sh -h

# List all tasks
./taskman.sh -t 2026-12-17 -l all

# Show overdue tasks
./taskman.sh -t 2026-12-17 -l overdue

# Show tasks due today
./taskman.sh -t 2026-12-17 -l today

# Show tasks due this week
./taskman.sh -t 2026-12-17 -l week

# Show blocked tasks
./taskman.sh -t 2026-12-17 -l blocked

# Show project progress
./taskman.sh -t 2026-12-17 -R

# Generate notifications
./taskman.sh -t 2026-12-17 -n
```

-   `-h`: display help and use it alone.
-   `-f DIR`: select a different data directory.
-   `-t DATE`: set the reference date.
-   `-l VIEW`: list `all`, `overdue`, `today`, `week`, or `blocked`.
-   `-R`: display the project progress report.
-   `-n`: run notification mode.

The current code accepts exactly one action from `-l`, `-R`, or `-n`.
The `-f` and `-t` options can be used with an action.

## 9. Cron and Notifications

### What is Cron?

Cron is a Linux service that runs commands automatically at scheduled
times. Instead of opening the program and choosing the notification
service manually every day, we can ask Cron to run our script for us.
Cron starts the command; our Bash script performs the actual deadline
checking and writes the notification messages. [Cron
documentation](https://ubuntu.com/os/docs/latest/how-to/system-management/process-management/).

### How Cron is used in our project

We use the script's notification mode:

``` bash
./taskman.sh -n
```

When this option is selected, `main_menu()` calls `run_notifications()`.
That function uses `deadline_scan()` to find non-completed tasks that
are overdue or due within the next two days. The results are appended to
`data/notifications.log`. If there are no matching tasks, the script
writes an OK message. Notification mode does not update `tasks.txt` or
`projects.txt`.

### Our daily schedule

The required schedule is 08:00 every day. A crontab entry has five time
fields followed by the command:

``` cron
0 8 * * * /absolute/path/to/taskman.sh -n 2>> /absolute/path/to/data/cron_errors.log
```

The five fields mean:

  Field            Value Meaning
  -------------- ------- ------------------------
  Minute             `0` At minute zero
  Hour               `8` At 08:00
  Day of month       `*` Every day of the month
  Month              `*` Every month
  Day of week        `*` Every day of the week

Therefore, `0 8 * * *` means every day at 08:00. The script path and the
`data` path must be replaced with the real absolute paths on the
computer where the job is installed.

### Commands and symbols used with Cron

-   `crontab -e`: opens the current user's crontab so we can add or edit
    scheduled jobs.
-   `crontab -l`: displays the installed crontab. We use its output as
    evidence of the schedule that is configured.
-   `crontab -r`: removes the current user's crontab, so it should be
    used carefully.
-   `-n`: an option in our own `taskman.sh` program. It selects
    notification mode and does not open the interactive menu.
-   `*`: means every allowed value in that Cron time field.
-   `>>`: appends output to a file without replacing its previous
    content.
-   `2>>`: appends standard error (file descriptor 2) to a file. In our
    example, errors are appended to `cron_errors.log` so they can be
    checked later. This does not redirect normal standard output.
-   `*/2`: means every two minutes. It can be used temporarily while
    testing a Cron job, but the submitted schedule must be daily at
    08:00.

For example, the command below edits the schedule, and the next command
shows what is installed:

``` bash
crontab -e
crontab -l
```

### Why absolute paths matter

Cron runs jobs with a limited environment. It may not use the same
working directory or shell settings as our normal terminal session. For
this reason, the Cron entry uses an absolute path to `taskman.sh`, and
the script locates its `data` directory relative to the script file.
This allows the program to find its data even when Cron starts it from
another directory.

### How the Cron process connects to our functions

``` text
Cron schedule (08:00 every day)
             |
             v
      taskman.sh -n
             |
             v
         main_menu()
             |
             v
    run_notifications()
             |
             v
       deadline_scan()
             |
             v
       date_diff_days()
             |
             v
    notifications.log
```

Cron only schedules and starts the command. The functions in
`taskman.sh` perform the deadline checks and create the log entries.

For our project submission, `crontab.txt` stores the Cron entry, and the
output of `crontab -l` shows the installed schedule. The
`notifications.log` should contain entries generated by scheduled runs,
not only by manually running `./taskman.sh -n`.

## 10. Testing

### Our Cookie Business sample dataset

We created sample data based on a small Cookie Business. This theme
gives the projects and tasks a realistic context instead of using
unrelated example records. The dataset contains **3 projects and 31
tasks**, stored in `projects.txt` and `tasks.txt`.

The projects represent different parts of running a cookie business, and
the tasks represent the work needed to prepare, produce, organize, and
manage that work. The records use project and task IDs, owners,
priorities, statuses, due dates, categories, dependencies, and
recurrence values in the same format required by the program.

The sample data is designed to exercise the main project rules and
reports:

-   **Project records:** active projects and an archived project, so we
    can check project listing and archive-related behavior.
-   **Overdue tasks:** tasks with due dates before the reference date,
    to check overdue detection and deadline reports.
-   **Tasks due today and this week:** tasks with dates matching the
    selected reference date and the following seven days.
-   **Dependencies:** tasks that depend on other tasks, including a
    dependency chain of at least three tasks. This helps test blocked
    tasks and the rule that a task cannot be completed before its
    dependencies are completed.
-   **Recurring tasks:** daily, weekly, and monthly tasks. The monthly
    example includes a due date on the 31st to check month-end handling.
-   **Completed tasks:** examples completed on time and late, so the
    statistics report can compare completion dates with due dates.
-   **Different priorities and statuses:** High, Medium, and Low
    priorities, along with Pending, In-Progress, and Completed tasks, to
    exercise filtering, sorting, and statistics.

The reference date can be fixed with `-t DATE` while testing. This is
important because a task's status as overdue, due today, or due soon
depends on the date used for the test. For example:

``` bash
./taskman.sh -t 2026-12-17 -l overdue
./taskman.sh -t 2026-12-17 -l today
./taskman.sh -t 2026-12-17 -l week
./taskman.sh -t 2026-12-17 -R
```

The date above is an example reference date; use the date that matches
the sample records when running the tests.

### Function and feature testing

The submitted project does not include a separate automated test
directory. The following manual test cases can be performed using the
interactive menu and command-line options. They describe the action,
reference date when relevant, and expected result. Record the actual
result after running each case; do not mark a case as passed before
checking the program output and data files.

| Test | Command or menu input | Reference date | Expected result |
|---|---|---|---|
| List all tasks | `./taskman.sh -t 2026-12-17 -l all` | 2026-12-17 | All task records are displayed. |
| List overdue tasks | `./taskman.sh -t 2026-12-17 -l overdue` | 2026-12-17 | Non-completed tasks with due dates before 2026-12-17 are displayed. |
| List tasks due today | `./taskman.sh -t 2026-12-17 -l today` | 2026-12-17 | Non-completed tasks due on 2026-12-17 are displayed. |
| List tasks due this week | `./taskman.sh -t 2026-12-17 -l week` | 2026-12-17 | Non-completed tasks due within the next seven days are displayed. |
| List blocked tasks | `./taskman.sh -t 2026-12-17 -l blocked` | 2026-12-17 | Tasks with missing or unfinished dependencies are identified as blocked. |
| Project progress | `./taskman.sh -t 2026-12-17 -R` | 2026-12-17 | The progress report displays task totals and completion percentages for each project. |
| Generate notifications | `./taskman.sh -t 2026-12-17 -n` | 2026-12-17 | Matching overdue or due-soon messages are appended to `data/notifications.log`. |
| Add a project | Interactive menu: `1` (Manage Projects), then `1` (Add Project); enter a valid project name and owner | Use the selected reference date | A new project ID is generated and the project is saved with Active status. |
| Add a task | Interactive menu: `2` (Add Task); enter an active project ID and valid task details | Use the selected reference date | A new task ID is generated and the task is saved with Pending status. |
| Reject invalid input | Choose Add Task and enter an invalid date or priority | Use the selected reference date | The invalid value is rejected and the program asks for valid input again. |
| Prevent early completion | Choose Change Task Status (`4`) for a task whose dependency is unfinished | Use the selected reference date | The program refuses completion and identifies the unfinished or missing dependency. |
| Prevent deletion of a dependency | Choose Delete Task (`5`) for a task used as another task's dependency | Not date-dependent | The program refuses to delete the task. |
| Recurring task | Choose Change Task Status (`4`) and complete an eligible recurring task | Use the selected reference date | The completed occurrence is saved and a new occurrence is created with the next due date. |
| Archive project | Manage Projects (`1`), then Archive Project (`3`); select a project with unfinished tasks | Not date-dependent | The program refuses to archive the project. |

For date-dependent cases, the `-t` option fixes the reference date so
that results are repeatable. The dates and task IDs above are examples;
select records in the sample dataset that meet the stated conditions.
After each test, inspect the relevant output and, when applicable,
`projects.txt`, `tasks.txt`, `activity.log`, or `notifications.log`.
Fill in the actual result and PASS/FAIL status in your own test record.

## 11. Learning Resources

We used the official **ENCS3130 Shell Scripting Project: Task & Project
Manager** handout as the main reference for the project requirements and
rules. We also used W3Schools' Bash Tutorial to review Bash syntax and
concepts.

-   **Course reference:** ENCS3130 Shell Scripting Project: Task &
    Project Manager handout.
-   **W3Schools --- Bash Tutorial:** https://www.w3schools.com/bash/
-   **W3Schools --- Bash Functions:**
    https://www.w3schools.com/bash/bash_functions.php
-   **W3Schools --- Bash Syntax:**
    https://www.w3schools.com/bash/bash_syntax.php

The course handout explains what the program must do. W3Schools is an
additional learning resource for understanding the Bash features used in
our code.

### Cron resources

-   **Ubuntu documentation --- Process management and Cron:**
    https://ubuntu.com/os/docs/latest/how-to/system-management/process-management/
-   **Ubuntu `crontab(5)` manual --- Cron schedule format and
    environment:**
    https://manpages.ubuntu.com/manpages/noble/man5/crontab.5.html
-   **Ubuntu `crontab(1)` manual --- `crontab -e` and `crontab -l`:**
    https://manpages.ubuntu.com/manpages/noble/man1/crontab.1.html

These resources explain how Cron schedules commands, how the five
schedule fields work, how to edit and display a user's crontab, and why
Cron jobs may run with a different environment from an interactive
terminal.
