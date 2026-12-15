# Task Scheduler and PowerShell Automation — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. Task components

| Component | Purpose |
|---|---|
| General | Name, description, principal and run level |
| Triggers | Schedule or event that initiates execution |
| Actions | Executable, arguments and working directory |
| Conditions | Idle, battery, network and wake requirements |
| Settings | On-demand execution, missed starts, retry, timeout and concurrent instances |
| History | Operational records for the task |

Ready means the task can run; Running means execution is in progress; Queued is a reported pending state; Disabled prevents execution. The internal missed-schedule queue is not directly enumerated by standard task cmdlets.

## 2. Useful commands

```powershell
Get-ScheduledTask -TaskPath '\LionraForge\'
Get-ScheduledTaskInfo -TaskName 'Daily Disk Space Report' -TaskPath '\LionraForge\'
(Get-ScheduledTask -TaskName 'Daily Disk Space Report' -TaskPath '\LionraForge\').Settings
Get-ScheduledTask | Where-Object State -eq 'Queued'
Get-WinEvent -LogName 'Microsoft-Windows-TaskScheduler/Operational' -MaxEvents 50
Import-Csv 'C:\LionraForge\Reports\DiskSpaceReport.csv' | Select-Object -Last 2
```

`Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3"` selects fixed logical drives. `Export-Csv -Append -NoTypeInformation` adds rows without replacing prior measurements. PowerShell's `1GB` means one GiB.

## 3. Event IDs and results

| Log | ID | Meaning |
|---|---|---|
| TaskScheduler/Operational | 100 | Task started |
| TaskScheduler/Operational | 102 | Task completed |
| TaskScheduler/Operational | 107 | Scheduled trigger |
| TaskScheduler/Operational | 110 | Manual trigger |
| TaskScheduler/Operational | 114 | Missed task started |
| TaskScheduler/Operational | 129 | Task process created |
| TaskScheduler/Operational | 140 | Task registration updated |
| TaskScheduler/Operational | 153 | Missed task start rejected |
| TaskScheduler/Operational | 200 | Action started |
| TaskScheduler/Operational | 201 | Action completed; inspect return code |
| Security | 4624 | Successful logon; Type 4 = Batch |
| Security | 4634 | Logon session terminated |
| Security | 4648 | Explicit credentials used |
| Security | 4776 | Credential validation; 0x0 = success |

| Result | Interpretation in this lab |
|---|---|
| 0x0 | Successful reported execution; verify CSV separately |
| 0xFFFD0000 | Observed during deliberately wrong script path |
| 0x800710E0 | Observed missed-start rejection, confirmed by Event 153 |
| 0x41301 | Task running (observed for existing update task) |

## 4. Troubleshooting reference

| Symptom | Check |
|---|---|
| Report exists but no task history | Direct script launch versus registered task; logging enabled |
| Ready but report missing | Last Run Time and Last Run Result, action path, arguments and working directory |
| Task fails after account change | Credentials, logon rights, permissions and execution policy |
| Missed execution | Trigger, host availability, StartWhenAvailable and Event 153/114 |
| Background authentication | Security events, account, logon type and matching logon IDs |
| Report contains no recent rows | Script output path, write permissions, timestamp and action result |

For imported tasks, replace machine-specific principals and check paths, trigger and security options. The original export contains no stored password. Use a dedicated least-privilege identity for production jobs and set an appropriate timeout and error-handling policy. Do not infer the result from a task state or event ID alone.