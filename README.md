# taskman-project
```text
CRON: daily deadline notifications 

1. PURPOSE:
taskman.sh has a notification mode (-n). It appends one line to
data/notifications.log for every non-completed task that is overdue or
due within the next 2 days (or a single "OK" line if there is nothing
to report). A cron job runs this mode automatically every day, so the
log fills up without anyone opening the program.

2. THE CRONTAB ENTRY (also saved in crontab.txt):
0 8 * * * /home/eman/taskman-project/taskman.sh -n 2>> /home/eman/taskman-project/data/cron_errors.log

  0                 minute 0
  8                 hour 8 (24-hour clock)
  *                 every day of the month
  *                 every month
  *                 every day of the week
  /home/eman/...    absolute path of the script (cron does not expand ~)
  -n                notification mode (read-only for task data)
  2>> ...           appends any error messages to data/cron_errors.log
                    instead of losing them

3. HOW THE CRON ENVIRONMENT DIFFERS FROM A TERMINAL:
- PATH: a terminal has a long PATH built by the login files. Cron
  starts jobs with a minimal PATH.
- Working directory: in a terminal it is the folder where the user is.
  Cron starts the job in the user's home directory, not in the project
  folder, so relative paths such as ./data would point to the wrong place.
- Shell and startup files: cron runs the command with /bin/sh by
  default and does not read ~/.bashrc or ~/.profile, so aliases and
  variables defined there do not exist.
- Environment variables: variables set in the terminal (for example
  TODAY) are not available to a cron job.
- No terminal: there is no keyboard input and no screen. A script that
  waits for input (read) or needs a TERM setting would hang or fail.
- Output: normal output and errors are not shown anywhere. Without a
  redirection they are mailed to the user or discarded.
- Clock: the job runs according to the computer's system clock.


```
