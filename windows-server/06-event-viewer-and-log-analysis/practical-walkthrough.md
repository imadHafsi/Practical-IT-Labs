# Event Viewer and Log Analysis — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

The exercises use the existing SERVER1 lab and its historical events. The steps below reproduce the inspection process; there is no need to change the server configuration or generate new failures. The timestamps refer to the original exercise on 13 December 2026.

## 1. Inspect System events

1. Press Win + R, enter `eventvwr.msc` and open Windows Logs > System.
2. Select Filter Current Log in the Actions pane. Choose Service Control Manager under Event sources and a time range covering the service exercise. The original screenshot used Last hour; use a custom historical range when revisiting it.
3. Enter `7036,7040` to narrow the investigation to state and startup changes. The original overview contains 70 SCM events in its time range and includes other services.
4. Open individual records and verify the service name in the General tab. Use Details to inspect structured fields when needed.
5. Sort by date and time and record the actual sequence. Do not assign other services' events to Print Spooler simply because they share an ID.

![filtered scm](evidence/system/01-filtered-scm.webp)

![7036 stopped](evidence/system/02-7036-stopped.webp)

![7040 disabled](evidence/system/03-7040-disabled.webp)

![7040 manual](evidence/system/04-7040-manual.webp)

![7040 automatic](evidence/system/05-7040-automatic.webp)

![7036 running](evidence/system/06-7036-running.webp)

The five selected events establish that the service was stopped, disabled, changed to Manual, restored to Automatic and started. The recorded interval from stop to running was 61 seconds. Startup type and current service state are separate properties.

## 2. Inspect Security events

Open Windows Logs > Security with sufficient privileges. Select Filter Current Log and enter `4720,4722,4724,4725,4726,4731,4732,4738`. Open each relevant event. Identify Subject (initiating identity), Target/New Account or Group/Member (affected identity), audit outcome and timestamp. Use the actual event message rather than the list alone to identify the operation.

### Account creation, deletion and SID correlation

The first 4720 and 4726 records show Ahmed with RID 1000 at 00:03:45. The second 4720 at 00:04:28 resolves the account as SERVER1\Ahmed in General. Open Details > Friendly View, expand EventData and inspect `TargetSid`, which ends in 1001. The original Administrator SID ends in 500; SubjectLogonId is `0x3F917`.

![4720 account creation](evidence/security/01-4720-account-creation.webp)

![4726 account deletion](evidence/security/02-4726-account-deletion.webp)

![4720 target sid](evidence/security/03-4720-target-sid.webp)

![account history](evidence/security/04-account-history.webp)

To reproduce the historical account filter, open Filter Current Log > XML, select Edit query manually, confirm the warning and replace the query with:

```xml
<QueryList>
  <Query Id="0" Path="Security">
    <Select Path="Security">
      *[System[(EventID=4720 or EventID=4722 or EventID=4724 or EventID=4725 or EventID=4726 or EventID=4738)]]
      and *[EventData[Data[@Name='TargetUserName']='Ahmed']]
    </Select>
  </Query>
</QueryList>
```

This selects Ahmed's account-management records; group membership events use different event fields. The recovered filter showed 18 events. A separate deletion test is not necessary.

### Group management and password recovery

Inspect event 4731 (group created), then 4732 (member added). Verify IT-Support and the member SID/account. Next inspect 4724 (password reset attempt); check Audit Success and compare with the earlier successful authentication after reset. A password reset is different from a user changing their own password (4723).

![4731 group created](evidence/security/05-4731-group-created.webp)

![4732 member added](evidence/security/06-4732-member-added.webp)

![4724 password reset](evidence/security/07-4724-password-reset.webp)

### Account disabling and enabling

Inspect 4725 and 4722 and compare the subject, target and timestamps. The selected disable event at 11:12:58 precedes the failed authentication at 11:14:02; the enable event at 11:14:37 follows it. Disabling preserves the account identity, whereas deletion removes it.

![4725 disabled](evidence/security/08-4725-disabled.webp)

![4722 enabled](evidence/security/10-4722-enabled.webp)

## 3. Authentication and session analysis

Filter Security for `4624,4625,4634,4647`. For failed logons, inspect Account For Which Logon Failed, Logon Type, Failure Reason, Status and Sub Status. For successful logons, use the New Logon section rather than confusing the Subject Logon ID with the new session identifier.

### Compare failed authentication reasons

![4625 wrong password](evidence/security/11-4625-wrong-password.webp)

![4625 disabled account](evidence/security/09-4625-disabled-account.webp)

The incorrect-password record has `0xC000006D` / `0xC000006A`; the disabled-account record has `0xC000006E` / `0xC0000072`. Both are Logon Type 2 and Audit Failure. The second record identifies the Administrator subject, Ahmed target, and reason Account currently disabled.

A targeted XML filter for disabled-account failures is:

```xml
<QueryList>
  <Query Id="0" Path="Security">
    <Select Path="Security">
      *[System[EventID=4625]]
      and *[EventData[Data[@Name='TargetUserName']='Ahmed'
        and (Data[@Name='Status']='0xc0000072' or Data[@Name='SubStatus']='0xc0000072')]]
    </Select>
  </Query>
</QueryList>
```

If no records match, remove the status conditions and inspect the actual values. XML string comparisons may depend on the exact representation in the event.

### Correlate a successful logon and logoff

![4624 interactive](evidence/security/12-4624-interactive.webp)

![4624 session details](evidence/security/13-4624-session-details.webp)

![4647 user logoff](evidence/security/14-4647-user-logoff.webp)

![4634 session end](evidence/security/15-4634-session-end.webp)

Compare the account, computer and Logon ID `0x1A201D9` across the successful logon, user-initiated logoff and session termination. The two logoff events have different meanings. Their timestamps are 15:17:09 and 21:57:28 respectively; the cause of the delay was not established. The session interval is not a measurement of user activity. Logon IDs are local to a computer and boot session.

## 4. Inspect Application events

1. Select Windows Logs > Application > Filter Current Log.
2. Select Critical and Error to inspect the initial failures. Open the Security-SPP 8198 event and read the complete message and error code.
3. Open an elevated command prompt or PowerShell and run `slmgr /xpr` to check the actual activation state. The dialog confirms the evaluation expiry on 10 June 2027. Do not perform activation repair solely because an old error exists.

![8198 activation error](evidence/application/01-8198-activation-error.webp)

![activation status](evidence/application/02-activation-status.webp)

4. Clear or adjust the filter and inspect Windows Error Reporting event 1001. Read the problem event name and parameters. The LiveKernelEvent report shows code 1a8; it is not a proven diagnosis of the graphics subsystem or a reason to change VMware settings.
5. Filter event IDs `1000,1002,1026` without excluding Information. Inspect the provider of the returned 1000 events. The observed LoadPerf informational events were not application crashes. No matching crash/hang/.NET errors were found in this filtered result.

![1001 live kernel event](evidence/application/03-1001-live-kernel-event.webp)

![1000 loadperf](evidence/application/04-1000-loadperf.webp)

## 5. Create and inspect a Custom View

1. In Event Viewer select Create Custom View.
2. Set Logged to Any time, choose By log and select Security.
3. Enter event ID `4625`. Leave other criteria unrestricted.
4. Select OK, name the view **Failed Logon Attempts** and save it under Custom Views.
5. Open the saved view and inspect the matching records. The original view displayed 15 events.
6. To inspect its configuration, right-click the view > Properties > Edit Filter. Open the Filter and XML tabs. The XML tab shows the following saved query (manual editing is not needed to view it):

```xml
<QueryList>
  <Query Id="0" Path="Security">
    <Select Path="Security">*[System[(EventID=4625)]]</Select>
  </Query>
</QueryList>
```

![saved view](evidence/custom-views/01-saved-view.webp)

![view properties](evidence/custom-views/03-view-properties.webp)

![gui filter](evidence/custom-views/04-gui-filter.webp)

![xml query](evidence/custom-views/05-xml-query.webp)

![failed logon results](evidence/custom-views/02-failed-logon-results.webp)

A Custom View stores filter criteria and displays matching records from the underlying log. It is not a copy of the events. New events can appear when refreshed, and older events may disappear due to retention.

## 6. Final verification

The screenshots document the actual records, historical account identities and saved view. No new changes were made to reproduce these historical findings. The delayed session termination and LiveKernelEvent remain observations without confirmed root causes. Batch logon events will be documented with Task Scheduler.