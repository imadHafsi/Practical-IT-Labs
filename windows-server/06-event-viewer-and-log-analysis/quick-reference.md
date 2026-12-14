# Event Viewer and Log Analysis — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. GUI navigation

| Task | Path |
|---|---|
| Open Event Viewer | `eventvwr.msc` |
| Inspect system activity | Windows Logs > System |
| Inspect authentication and account auditing | Windows Logs > Security |
| Inspect application events | Windows Logs > Application |
| Filter by time, source or ID | Filter Current Log |
| Inspect structured event fields | Event Properties > Details > Friendly View / XML View |
| Use XPath | Filter Current Log > XML > Edit query manually |
| Save reusable filter | Create Custom View |
| Inspect saved filter | Custom View > Properties > Edit Filter |

## 2. Event reference

| Log / provider | ID | Meaning |
|---|---|---|
| System / Service Control Manager | 7036 | Service state changed |
| System / Service Control Manager | 7040 | Startup type changed |
| Security | 4720 / 4726 | Account created / deleted |
| Security | 4722 / 4725 | Account enabled / disabled |
| Security | 4723 / 4724 | Password change / reset attempt |
| Security | 4738 | Account changed |
| Security | 4731 / 4732 | Local security group created / member added |
| Security | 4624 / 4625 | Successful / failed logon |
| Security | 4647 / 4634 | User initiated logoff / session terminated |
| Security | 4648 / 4776 | Explicit credentials / credential validation |
| Application / Security-SPP | 8198 | Activation-related error in this lab |
| Application / Windows Error Reporting | 1001 | Error report (inspect report data) |
| Application / LoadPerf | 1000 | Informational performance-counter event in this lab |

IDs must be interpreted with provider, log and event data. Events 4723, 4648 and 4776 are included as reference; batch authentication is covered with scheduled tasks.

## 3. Authentication reference

| Logon type | Meaning |
|---|---|
| 2 | Interactive |
| 3 | Network |
| 4 | Batch |
| 5 | Service |
| 10 | Remote interactive |

| Code | Meaning |
|---|---|
| `0xC000006D` | Logon failure |
| `0xC000006A` | Incorrect password |
| `0xC000006E` | Account restriction |
| `0xC0000072` | Account disabled |

Observed pairs: wrong password `006D/006A`, disabled account `006E/0072` (full codes above). Correlate computer, boot session, account and Logon ID. Subject identifies the initiating context; Target or New Logon identifies the affected identity or created session. A SID identifies the security principal; its last component is the RID.

## 4. Saved XML filter

```xml
<QueryList>
  <Query Id="0" Path="Security">
    <Select Path="Security">*[System[(EventID=4625)]]</Select>
  </Query>
</QueryList>
```

The query selects all retained Security 4625 events. It does not modify logs or create alerts.

## 5. Troubleshooting reference

| Observation | Next check |
|---|---|
| Service stopped | Inspect SCM 7036, current state and dependencies |
| Unexpected startup configuration | Inspect SCM 7040 and initiating user |
| Failed logon | Check target, logon type, status and substatus |
| Account recreated | Compare historical and current SID; review permissions |
| Logoff records far apart | Correlate session IDs, not usernames alone |
| Activation error | Verify current activation with `slmgr /xpr` |
| Application event 1000 | Check provider and full message before diagnosing |
| Missing event | Check filter, time range, audit policy and retention |

