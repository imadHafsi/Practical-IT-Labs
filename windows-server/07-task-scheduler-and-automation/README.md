# Task Scheduler and PowerShell Automation

## Introduction

After working with Event Viewer and log analysis, I moved on to Task Scheduler to understand how Windows automates administrative tasks, executes PowerShell scripts and handles scheduled operations when a user is not logged on.

For the practical exercise, I created a daily disk-space reporting task on SERVER1 and used Task Scheduler, PowerShell and Event Viewer to investigate its execution and troubleshoot different problems.

[Practical walkthrough](practical-walkthrough.md) · [Quick reference](quick-reference.md)

## Lab objectives

- Understand Windows Task Scheduler and its components.

- Inspect existing scheduled tasks.

- Create a PowerShell script for disk-space reporting.

- Configure automatic and manual task execution.

- Execute scheduled tasks in a non-interactive security context.

- Investigate task failures using Event Viewer and PowerShell.

- Configure and verify missed-schedule recovery.

- Export a scheduled task configuration.

## Lab environment

| Property | Configuration |
| --- | --- |
| Server | SERVER1 |
| Operating system | Windows Server 2025 Standard Evaluation (Desktop Experience) |
| Environment | Standalone VMware VM, WORKGROUP |
| Physical host | Aero |
| Account | Administrator |
| Administration tools | Task Scheduler, PowerShell, Event Viewer |
| Local volumes | C:, E: |
| Exercise dates | 13–15 December 2026 |

## 1. Task Scheduler fundamentals

Windows Task Scheduler allows applications and administrators to execute programs, scripts and maintenance operations automatically.

A scheduled task can run at a specific time, during system startup, when a user logs on or when a particular event occurs.

| Component | Purpose |
| --- | --- |
| General | Task identity, description and security context |
| Triggers | Determines when the task runs |
| Actions | Determines what the task executes |
| Conditions | Defines additional requirements for execution |
| Settings | Controls execution, retries and missed schedules |
| History | Records task activity and execution results |

### Task status

| Status | Meaning |
| --- | --- |
| Ready | The task is available for execution |
| Running | The task is currently executing |
| Queued | Execution is pending |
| Disabled | The task is prevented from executing |

Ready does not necessarily mean that the previous execution was successful. The Last Run Result and actual output must also be checked.

## 2. Inspecting existing scheduled tasks

Before creating my own task, I inspected the existing Microsoft Edge update tasks to understand how applications use Task Scheduler.

I examined their triggers, actions, conditions and execution account. The Core update task was configured to execute under the SYSTEM account.

![Existing Microsoft Edge scheduled tasks](evidence/existing-tasks/01-edge-task-list.webp)

![Existing task triggers](evidence/existing-tasks/02-core-triggers.webp)

![Existing task action](evidence/existing-tasks/03-core-action.webp)

This inspection demonstrated how applications perform background maintenance without requiring a user to launch them manually.

## 3. PowerShell disk-space reporting

I created a PowerShell script to collect disk-space information from the fixed local drives on SERVER1.

The script uses `Get-CimInstance` and the `Win32_LogicalDisk` class to retrieve storage information.

```powershell
Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3"
```

The filter excludes removable and optical drives.

The report contains:

- Computer name.

- Timestamp.

- Drive letter.

- Total capacity.

- Available capacity.

- Percentage of free space.

I used `Export-Csv` with the `-Append` parameter to preserve previous measurements instead of replacing the report every time the script executes.

The original script and report are available here:

- [DiskSpaceReport.ps1](scripts/DiskSpaceReport.ps1)

- [DiskSpaceReport.csv](reports/DiskSpaceReport.csv)

PowerShell's `1GB` constant represents 2^30 bytes. The capacity values in the report therefore represent GiB, although the column names use GB.

## 4. Creating the scheduled task

I created a folder named LionraForge in Task Scheduler Library and registered a task named Daily Disk Space Report.

| Property | Configuration |
| --- | --- |
| Task name | Daily Disk Space Report |
| Task folder | `\LionraForge\` |
| Script | `C:\LionraForge\Scripts\DiskSpaceReport.ps1` |
| Report | `C:\LionraForge\Reports\DiskSpaceReport.csv` |
| Trigger | Daily |
| Initial execution time | 22:50 |
| Final execution time | 23:22 |

### Task action

I configured the task to launch Windows PowerShell and pass the script path as an argument.

| Field | Value |
| --- | --- |
| Program/script | `C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe` |
| Add arguments | `-NoProfile -NonInteractive -File "C:\LionraForge\Scripts\DiskSpaceReport.ps1"` |
| Start in | `C:\LionraForge\Scripts` |

![PowerShell action configuration](evidence/task-configuration/04-corrected-action.webp)

### Scheduled and manual execution

I verified automatic execution through the configured daily trigger and manual execution using the Run option in Task Scheduler.

| Execution | Event ID |
| --- | --- |
| Scheduled execution | 107 |
| Manual execution | 110 |
| Task started | 100 |
| Action started | 200 |
| Action completed | 201 |
| Task completed | 102 |

![Scheduled execution history](evidence/execution/02-scheduled-execution.webp)

![Manual task execution](evidence/execution/03-manual-trigger.webp)

I also inspected the CSV report to confirm that the script was producing new measurements.

## 5. Background execution and authentication

Initially, the task was configured to run only when Administrator was logged on. I then changed the security configuration to allow execution without requiring an interactive session.

![Background execution configuration](evidence/task-configuration/08-background-general.webp)

I correlated Task Scheduler activity with Security events recorded at 23:22 on 13 December.

| Time | Event ID | Observation |
| --- | --- | --- |
| 23:22:00 | 4648 | Explicit credentials used |
| 23:22:00 | 4776 | Credentials successfully validated |
| 23:22:00 | 4624 | Successful Batch logon |
| 23:22:01 | 4634 | Batch logon session terminated |

The successful logon and logoff records shared Logon ID `0x239D53F`.

![Successful Batch logon](evidence/security/04-4624-batch-logon.webp)

![Batch session termination](evidence/security/03-4634-batch-logoff.webp)

Logon Type 4 identifies a Batch logon, unlike the interactive Logon Type 2 examined in the previous authentication exercises.

The records verified the background security context. They do not independently establish whether another interactive session was open.

## 6. Troubleshooting

### Case 01 — CSV report updated but no task history

During testing, I noticed that the CSV report contained a new measurement at 22:52:51, but Task Scheduler did not show a corresponding execution.

I refreshed the task history, inspected the Operational event log and checked the last execution information using PowerShell.

```powershell
Get-ScheduledTaskInfo -TaskName "Daily Disk Space Report" `
    -TaskPath "\LionraForge\"
```

The last registered execution was still 22:50.

I realised that I had executed the PowerShell script directly rather than running the registered scheduled task.

After selecting Run in Task Scheduler, Event 110 appeared at 23:03:50.

![Task execution information](evidence/troubleshooting/03-last-run-information.webp)

The problem was not a failure of Task Scheduler or its logging mechanism. Direct script execution does not generate a scheduled-task execution record.

### Case 02 — Incorrect PowerShell script path

To practise troubleshooting a failed task, I deliberately changed the action arguments to reference a nonexistent script named `DiskSpaceReport_TEST.ps1`.

The task returned the following result:

```text
0xFFFD0000
```

![Incorrect script path execution result](evidence/troubleshooting/05-wrong-path-result.webp)

Although the task returned to Ready, the expected CSV measurements were not generated.

I restored the correct script path and executed the task again.

![Successful execution after restoration](evidence/troubleshooting/07-restored-result.webp)

The result returned to `0x0`, and the CSV report contained new measurements.

This controlled exercise demonstrated why checking the task status alone is insufficient.

### Case 03 — Missed scheduled execution

On 14 December, I noticed that the daily task displayed the following Last Run Result:

```text
The operator or administrator has refused the request.
(0x800710E0)
```

![Missed scheduled execution result](evidence/troubleshooting/09-missed-run-result.webp)

I inspected the TaskScheduler Operational log and found Event 153 — Missed task start rejected.

![Event 153](evidence/troubleshooting/10-event-153.webp)

My physical laptop had been powered off, so SERVER1 was unavailable during the missed schedule.

The task was also configured without the option to execute after a scheduled start was missed.

I enabled:

**Run task as soon as possible after a scheduled start is missed.**

![Corrected task settings](evidence/task-configuration/11-corrected-settings.webp)

I verified the configuration using PowerShell. `StartWhenAvailable` returned True.

### Verifying missed-schedule recovery

I temporarily changed the daily trigger to 10:10 AM on 15 December, shut down SERVER1 before the scheduled time and started it afterwards.

The task did not execute immediately after startup. Missed tasks can be queued internally before execution.

At 10:20:36, Event 114 confirmed that Task Scheduler had automatically started the missed task.

![Event 114 — Missed task started](evidence/troubleshooting/13-event-114.webp)

| Time | Event |
| --- | --- |
| 10:10:00 | Scheduled execution missed |
| 10:20:36 | Missed task automatically started |
| 10:20:36 | PowerShell action started |
| 10:20:41 | Action completed |

The recovered execution occurred 10 minutes and 36 seconds after the scheduled time.

![Successful recovered task result](evidence/troubleshooting/14-recovered-result.webp)

The Last Run Result returned to `0x0`, and two new disk-space measurements were appended to the report.

| Property | Before correction | After correction |
| --- | --- | --- |
| StartWhenAvailable | False | True |
| Recovery event | 153 | 114 |
| Execution | Rejected | Recovered |
| Last Run Result | `0x800710E0` | `0x0` |
| CSV generation | No new measurements | New measurements appended |

## 7. Final task configuration

After completing the recovery test, I restored the daily execution time to 23:22 while keeping missed-schedule recovery enabled.

| Setting | Final value |
| --- | --- |
| Account | SERVER1\Administrator |
| Logon type | Password |
| Run whether user is logged on or not | Enabled |
| Run with highest privileges | Unchecked |
| Daily trigger | 23:22 |
| Run on demand | Enabled |
| StartWhenAvailable | True |
| Automatic failure retries | Disabled |
| Wake computer | Disabled |
| Execution time limit | 72 hours |
| Multiple instances | Do not start a new instance |

I exported the final task configuration:

[Daily-Disk-Space-Report-Final.xml](configuration/Daily-Disk-Space-Report-Final.xml)

The XML contains a machine-specific account SID but does not contain the account password. When importing the task on another computer, the execution account and file paths may need to be updated.

The built-in Administrator account was used for this lab. In a production environment, a dedicated account with the required permissions would be more appropriate.

## 8. Results and lessons learned

The practical work verified:

- PowerShell-based disk-space reporting.

- Automatic and manual scheduled-task execution.

- Preservation of historical measurements in a CSV report.

- Batch authentication and logon session correlation.

- Troubleshooting using task history, execution results and Event Viewer.

- Recovery from an incorrect script path.

- Automatic recovery of a missed scheduled execution.

The final CSV report contains 18 data rows representing nine measurements of the two fixed local drives.

I learned that task status, execution results, event logs and actual script output must be considered together when troubleshooting Windows automation.

The restored evening schedule was verified through the final XML export. Automatic missed-schedule recovery was verified through the controlled test.
