# Task Scheduler and PowerShell Automation — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

## 1. Inspect existing tasks

Open `taskschd.msc` as Administrator. In Task Scheduler Library, inspect the Microsoft Edge update tasks (Core and UA). Open Properties and review General, Triggers, Actions and Conditions. Note the distinction between an executable and its arguments, the SYSTEM identity, and the difference between a running task and a successful previous execution. Do not change the existing tasks.

![Edge task list](evidence/existing-tasks/01-edge-task-list.webp)

![Core triggers](evidence/existing-tasks/02-core-triggers.webp)

![Core action](evidence/existing-tasks/03-core-action.webp)

![Core conditions](evidence/existing-tasks/04-core-conditions.webp)

![Core security context](evidence/existing-tasks/05-core-security-context.webp)

![Ua triggers](evidence/existing-tasks/06-ua-triggers.webp)

![Ua action](evidence/existing-tasks/07-ua-action.webp)

## 2. Prepare the script and report directories

Inspect fixed logical disks before automating the collection:

```powershell
Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" |
    Select-Object DeviceID,
        @{Name="TotalGB";Expression={[math]::Round($_.Size / 1GB, 2)}},
        @{Name="FreeGB";Expression={[math]::Round($_.FreeSpace / 1GB, 2)}},
        @{Name="FreePercent";Expression={[math]::Round(($_.FreeSpace / $_.Size) * 100, 2)}}
```

![Initial disk-space inspection](evidence/execution/01-disk-space-baseline.png)

Create `C:\LionraForge\Scripts` and `C:\LionraForge\Reports` using File Explorer. Save the [original script](scripts/DiskSpaceReport.ps1) in Scripts. Run it directly from PowerShell using the following command (use an appropriate execution policy; do not globally disable it):

```powershell
& "C:\LionraForge\Scripts\DiskSpaceReport.ps1"
Import-Csv "C:\LionraForge\Reports\DiskSpaceReport.csv" | Format-Table
```

The first report contained two rows at 22:40:48. The append operation preserves earlier data. The script expects the Reports directory to exist and the executing identity to have write access. It does not implement explicit error handling, retention or alerting; these are possible future improvements.

## 3. Register the task

In Task Scheduler Library, right-click and create a folder named LionraForge. Select it and choose Create Task. In General, enter Daily Disk Space Report and the description shown in the screenshot. Initially I selected Administrator and Run only when user is logged on, with highest privileges unchecked.

![Initial General configuration](evidence/task-configuration/01-initial-general.webp)

In Actions choose New > Start a program. I initially entered the `.ps1` path as the program. I then corrected it to launch PowerShell explicitly; the original direct-script action is evidence of the configuration progression, not a recommended configuration.

![Initial direct script action](evidence/task-configuration/02-initial-script-action.webp)

![Registered task](evidence/task-configuration/03-registered-task.webp)

Use these three fields:

| Field | Value |
|---|---|
| Program/script | `C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe` |
| Add arguments | `-NoProfile -NonInteractive -File "C:\LionraForge\Scripts\DiskSpaceReport.ps1"` |
| Start in | `C:\LionraForge\Scripts` |

`-NoProfile` avoids profile-specific behaviour; `-NonInteractive` prevents interactive prompts; `-File` selects the script. The working directory is supplied separately and is not quoted in the GUI. The XML export confirms the complete fields even where the screenshot truncates them.

![PowerShell action](evidence/task-configuration/04-corrected-action.webp)

![Edit Action dialog](evidence/task-configuration/10-edit-action.webp)

In Triggers choose New > On a schedule > Daily, every 1 day, initially 22:50 on 13 December. Enable the trigger; leave repetition, random delay and expiration unchecked. In Conditions leave idle, power, wake and network requirements disabled. In Settings the later original screenshot and XML show on-demand enabled, missed-start recovery disabled, no failure retries, 3-day time limit, forced termination enabled, no automatic deletion and IgnoreNew. These are the observed settings, not the previously suggested alternatives.

![Initial daily trigger](evidence/task-configuration/05-initial-daily-trigger.webp)

![Task conditions](evidence/task-configuration/06-conditions.webp)

![Original task settings](evidence/task-configuration/09-original-settings.webp)

## 4. Verify scheduled and manual execution

Enable All Tasks History in the Actions pane if necessary. Open the task History tab. For the scheduled run on 13 December, Event 107 at 22:50:00 was followed by process creation, action start and completion. Two CSV rows appeared at 22:50:01.

![Scheduled run history](evidence/execution/02-scheduled-execution.webp)

To manually execute the registered task, right-click it and select Run. This differs from launching the script directly. The observed manual trigger at 23:03:50 was Event 110. Check Last Run Result and the CSV; do not rely solely on Ready status.

![Manual task trigger](evidence/execution/03-manual-trigger.webp)

## 5. Genuine investigation: missing task history

I expected a task history entry for the report measurement at 22:52:51. Refreshing History did not show a new task run. I checked Event Viewer > Applications and Services Logs > Microsoft > Windows > TaskScheduler > Operational, and inspected the registered task with:

```powershell
Get-ScheduledTaskInfo -TaskName "Daily Disk Space Report" -TaskPath "\LionraForge\" |
    Format-List LastRunTime, LastTaskResult, NextRunTime, NumberOfMissedRuns
```

The last registered execution was still 22:50, result 0, with zero missed runs at that point. I realised I had executed the `.ps1` directly, rather than selecting Run on the registered task. The report was real but no task trigger was expected. Running through Task Scheduler then produced Event 110. This was not a logging malfunction.

![History refresh](evidence/troubleshooting/01-history-refresh.webp)

![Operational log](evidence/troubleshooting/02-operational-log.webp)

![Last run information](evidence/troubleshooting/03-last-run-information.webp)

![Manual operational log](evidence/troubleshooting/04-manual-operational-log.webp)

## 6. Simulated failure: incorrect script path

For this deliberate lab test, I edited the task arguments to refer to `DiskSpaceReport_TEST.ps1`, a nonexistent script. I ran the registered task at 23:08:06. The action returned decimal 4294770688 (`0xFFFD0000`) and the task returned to Ready. No corresponding 23:08 report rows were present. Event completion is not proof of successful output.

![Wrong-path Last Run Result](evidence/troubleshooting/05-wrong-path-result.webp)

![Wrong-path history](evidence/troubleshooting/06-wrong-path-history.webp)

I restored the arguments to the real `DiskSpaceReport.ps1`, saved, ran again and checked the result. Last Run Result returned to `0x0` and the CSV recorded both disks at 23:15:00. This established recovery from the deliberately introduced fault; the return code alone would not establish the cause in an unrelated incident.

![Restored execution result](evidence/troubleshooting/07-restored-result.webp)

![Restored task history](evidence/troubleshooting/08-restored-history.webp)

## 7. Background execution and Security events

In General select Run whether user is logged on or not, leave Do not store password unchecked and save with the lab Administrator credentials. Never enter a password into documentation or source control. The original background test trigger was 23:22. The saved export shows Password logon and LeastPrivilege run level.

![Credential prompt](evidence/task-configuration/07-credential-prompt.webp)

![Background execution configuration](evidence/task-configuration/08-background-general.webp)

![Scheduled background trigger](evidence/execution/04-background-trigger.webp)

In Event Viewer > Windows Logs > Security, filter for `4648,4776,4624,4634`. Inspect the event details, account and time. The 23:22:00 batch logon had Type 4, Administrator and new Logon ID `0x239D53F`. The 4634 record at 23:22:01 has the same ID. Event 4776 shows success `0x0`; Event 4648 shows explicit credential use. The records align with the scheduled trigger and report timestamp. Type 4 alone does not establish that no interactive session existed.

![4776 credential validation](evidence/security/01-4776-credential-validation.webp)

![4648 explicit credentials](evidence/security/02-4648-explicit-credentials.webp)

![4624 batch logon](evidence/security/04-4624-batch-logon.webp)

![4624 logon id](evidence/security/05-4624-logon-id.webp)

![4634 batch logoff](evidence/security/03-4634-batch-logoff.webp)

## 8. Genuine investigation: missed scheduled execution

On 14 December the task overview showed Last Run Result `0x800710E0` at 10:17:21. I investigated the Operational log with Filter Current Log > XML > Edit query manually:

```xml
<QueryList>
  <Query Id="0" Path="Microsoft-Windows-TaskScheduler/Operational">
    <Select Path="Microsoft-Windows-TaskScheduler/Operational">
      *[EventData[Data[@Name='TaskName']='\LionraForge\Daily Disk Space Report']]
    </Select>
  </Query>
</QueryList>
```

Event 153 explicitly states that a missed task start was rejected. Aero had been powered off, so SERVER1 could not execute while unavailable. The [original export](evidence/troubleshooting/original-task.xml) confirms StartWhenAvailable was false. This was a missed execution, not a PowerShell failure.

![Missed execution result](evidence/troubleshooting/09-missed-run-result.webp)

![Event 153 — missed start rejected](evidence/troubleshooting/10-event-153.webp)

### Apply and verify the correction

In Properties > Settings, enable Run task as soon as possible after a scheduled start is missed. Save and verify:

```powershell
(Get-ScheduledTask -TaskName "Daily Disk Space Report" -TaskPath "\LionraForge\").Settings |
    Format-List StartWhenAvailable, Enabled
```

![Corrected Settings tab](evidence/task-configuration/11-corrected-settings.webp)

![Saved settings verified](evidence/task-configuration/12-saved-settings-powershell.webp)

For a controlled test, I temporarily set the daily trigger to 10:10 on 15 December, shut down SERVER1 before that time and started it afterwards. I did not manually start the task. The initial overview still showed the earlier 09:40:34 error; the new recovery had not yet executed. Missed tasks can be queued internally with a default delay of ten minutes; a Ready state does not expose that internal queue.

![Temporary test trigger](evidence/troubleshooting/11-temporary-trigger.webp)

![Earlier result while recovery pending](evidence/troubleshooting/12-pending-recovery.webp)

At 10:20:36 Event 114 explicitly confirmed that the missed task was started according to the recovery setting. Events 129, 100 and 200 followed at the same time; Event 201 appeared at 10:20:41. The overview then showed Last Run Result `0x0`. The [latest CSV](reports/DiskSpaceReport.csv) contains 18 rows, including two new entries at 10:20:41: C: 60.46 GiB free (76.52%) and E: 24.95 GiB free (99.78%).

![Event 114 — missed task started](evidence/troubleshooting/13-event-114.webp)

![Successful recovered execution](evidence/troubleshooting/14-recovered-result.webp)

The [test export](evidence/troubleshooting/recovery-test-task.xml) retains the temporary trigger and StartWhenAvailable=true. After verifying the result, I restored the daily schedule to 23:22 and exported the [final configuration](configuration/Daily-Disk-Space-Report-Final.xml). Recovery does not power on the physical host or VM, nor recreate a historical measurement at the missed time. The successful test measured disk space when it actually ran.