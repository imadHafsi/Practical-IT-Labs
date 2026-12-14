# Event Viewer and Log Analysis

## Introduction

After working with Windows services, I moved to Event Viewer to understand how Windows records system activity, account changes and authentication attempts. Instead of relying only on the current configuration, I used historical events to reconstruct what happened on SERVER1 and compare the results with my earlier practical exercises.

[Practical walkthrough](practical-walkthrough.md) · [Quick reference](quick-reference.md)

## Lab objectives

- Explore System, Security and Application logs.
- Filter events by provider, ID, time and event data.
- Reconstruct service and account activity using historical records.
- Compare successful and failed authentication and correlate sessions.
- Investigate application events and verify the actual system state.
- Create a reusable Custom View and inspect its XML query.

## Lab environment

| Property | Configuration |
|---|---|
| Computer | SERVER1 |
| OS | Windows Server 2025 Standard Evaluation |
| Environment | Standalone WORKGROUP server in VMware Workstation |
| Accounts | Administrator, Ahmed |
| Local group | IT-Support |
| Main tool | Event Viewer (`eventvwr.msc`) |
| Original exercise date | 13 December 2026 |
| Additional historical evidence collected | 14 December 2026 |

## 1. Event logs and filtering

System records operating system, driver and service activity. Security contains audited account and authentication activity. Application records events from applications and supporting components. Setup and Forwarded Events are other Windows Logs categories. Applications and Services Logs contains component-specific channels.

I examined the event provider, ID, timestamp, level and message together. Information, Warning, Error and Critical describe severity; Audit Success and Audit Failure describe audited outcomes. A failed authentication can have Information level. A filter changes the displayed records, not the underlying log.

## 2. Service Control Manager timeline

I used the System log to reconstruct my Print Spooler exercise from the [Windows Services lab](../05-windows-services/README.md).

| Time | ID | Observed event |
|---|---|---|
| 11:44:49 | 7036 | Print Spooler stopped |
| 11:44:54 | 7040 | Automatic to Disabled |
| 11:45:12 | 7040 | Disabled to Manual (demand start) |
| 11:45:48 | 7040 | Manual to Automatic |
| 11:45:50 | 7036 | Print Spooler running |

The 7040 records identify SERVER1\Administrator as the user; 7036 records the service state without identifying the initiating user in the displayed User field. These are controlled changes, not evidence of a spontaneous crash. Actual printing was not tested.

![filtered scm](evidence/system/01-filtered-scm.webp)

![7036 running](evidence/system/06-7036-running.webp)

## 3. Account and group events

I compared Security events with my earlier [local users and permissions lab](../04-local-users-groups-and-permissions/README.md). Recovering older records revealed that Ahmed had been created twice.

| Time | ID | Observed action |
|---|---|---|
| 00:03:45 | 4720 | Ahmed created, RID 1000 |
| 00:03:45 | 4726 | Ahmed deleted, RID 1000 |
| 00:04:28 | 4720 | Ahmed created again, RID 1001 |
| 00:24:18 | 4731 | IT-Support local security group created |
| 00:24:35 | 4732 | Ahmed added to IT-Support |
| 10:59:56 | 4724 | Password reset, Audit Success |
| 11:12:24 | 4725 | Account disabled (filtered history) |
| 11:12:47 | 4722 | Account enabled (filtered history) |
| 11:12:58 | 4725 | Account disabled |
| 11:14:37 | 4722 | Account enabled |

All times are server-local on 13 December. The creation/deletion events share Administrator's Subject Logon ID `0x3F917`. The original SID ends in 1000 and the recreated SID ends in 1001; their machine SID prefix is the same. The same username does not mean the same security identity. Direct permissions assigned to the deleted SID do not automatically transfer. I recovered this as historical evidence rather than performing another deletion experiment; the reason for the original recreation is not established.

![4720 account creation](evidence/security/01-4720-account-creation.webp)

![4726 account deletion](evidence/security/02-4726-account-deletion.webp)

![4720 target sid](evidence/security/03-4720-target-sid.webp)

## 4. Authentication and session correlation

| Condition | Event | Logon type | Status | Substatus |
|---|---|---|---|---|
| Incorrect password | 4625 | 2 | `0xC000006D` | `0xC000006A` |
| Disabled account | 4625 | 2 | `0xC000006E` | `0xC0000072` |
| Successful interactive logon | 4624 | 2 | — | — |

The disabled-account attempt occurred at 11:14:02, between disabling and re-enabling Ahmed. The wrong-password attempt occurred at 12:46:01. The status identifies the broader failure category and the substatus provides more specific information. A NULL SID in the failed-logon target field does not prove that the account is nonexistent.

![4625 wrong password](evidence/security/11-4625-wrong-password.webp)

![4625 disabled account](evidence/security/09-4625-disabled-account.webp)

I also correlated Ahmed's successful logon and subsequent logoff records using New Logon ID `0x1A201D9` on SERVER1.

| Time | ID | Meaning |
|---|---|---|
| 15:16:19 | 4624 | Interactive logon, Elevated Token: No |
| 15:17:09 | 4647 | User initiated logoff |
| 21:57:28 | 4634 | Logon session terminated |

The interval from logoff initiation to session termination was 6 h 40 min 19 s. The total recorded session interval was 6 h 41 min 9 s. This does not establish continuous user activity. I did not establish the reason for the delayed termination.

## 5. Application events

I inspected a filtered Application log containing 34 Critical/Error results out of 511 total events at the time of the exercise.

| Provider / ID | Observation | Verification |
|---|---|---|
| Security-SPP / 8198 | Activation error `0xC004E028` (another activation operation underway) | `slmgr /xpr` confirmed evaluation activation until 10 June 2027 |
| Windows Error Reporting / 1001 | LiveKernelEvent, code `1a8` | Recorded report inspected; root cause not established |
| LoadPerf / 1000 | Informational performance-counter event | Provider and message checked; not an Application Error crash |

No activation repair or VMware configuration change was necessary during these investigations. Filtering for 1000, 1002 and 1026 returned eight informational LoadPerf 1000 events, not matching application crash, hang or .NET error records. Actual crash recovery was not tested. An event ID is meaningful in the context of its provider and message.

![8198 activation error](evidence/application/01-8198-activation-error.webp)

![activation status](evidence/application/02-activation-status.webp)

![1001 live kernel event](evidence/application/03-1001-live-kernel-event.webp)

![1000 loadperf](evidence/application/04-1000-loadperf.webp)

## 6. XML, XPath and Custom Views

I created a Custom View named **Failed Logon Attempts** for Security event 4625. It uses any time, all users and all computers in the selected log, without a specific level filter. It displayed 15 matching records when originally checked. This is a reusable view of retained events, not a separate log or an alerting system.

![saved view](evidence/custom-views/01-saved-view.webp)

![xml query](evidence/custom-views/05-xml-query.webp)

## Results and limitations

The practical work verified service-state and startup changes, local account and group auditing, two distinct authentication failure reasons, interactive session correlation, evaluation activation status and a saved failed-logon filter. I did not establish the root causes of the delayed logoff or LiveKernelEvent. The original account recreation was recovered from logs; SID effects on old file ACLs were not independently tested. Batch authentication is reserved for the scheduled-task lab.

The [walkthrough](practical-walkthrough.md) contains the detailed procedures and original screenshots grouped by topic.