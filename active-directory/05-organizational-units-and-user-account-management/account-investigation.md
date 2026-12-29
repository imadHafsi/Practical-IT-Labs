# Why could John save a file but no longer sign in?

[Overview](README.md) · [Walkthrough](practical-walkthrough.md) · [Quick reference](quick-reference.md)

I ran two controlled tests in my isolated domain on 28 December 2026. John was already working on CLIENT01 when I disabled his account. For the second test, I created a disposable user and assigned a policy to that user alone. I kept an independent administrator session available on DC01.

I had two questions about John. Had the disable action taken effect on DC01? If it had, what could John still do in the session he had already opened? I checked the local file before signing out. Once I ended the session, I could only test a new sign-in.

## Where I collected evidence

I read the directory with the ActiveDirectory module on DC01 and opened John's ordinary PowerShell window on CLIENT01. For account changes I used the lab administrator on DC01. Reading the Security log requires appropriate access on each machine. I kept an independent local administrator available so I could inspect a failed sign-in without giving John additional rights.

For a repeat test, check **Advanced Audit Policy Configuration → Audit Policies → Account Management → Audit User Account Management** for success auditing on DC01. For the rejected interactive logon, check **Logon/Logoff → Audit Logon** for failure auditing on CLIENT01. These are prerequisites for the records below. I did not need to infer the outcome from the presence or absence of a log entry alone.

## 1. I checked John's account before disabling it

I opened **Finance → John → Properties → Account** on DC01. The sign-in names were `john@lab.test` and `LAB\john`. **Account expires** was set to **Never**. The date alongside the inactive option was not an expiration date in force.

<details>
<summary>Evidence 17 · Never is selected and the displayed date field is inactive.</summary>

![Account options](evidence/04-disable-enable/17-account-options.webp)

</details>

The Account tab also offers **Logon Hours** and **Log On To**. I would check those if a failure followed a time or device pattern. I left them alone here. I wanted to change just one condition.

I left John signed in and saved his work. In ADUC I right-clicked **John → Disable Account**. On DC01 I ran the following read-only check.

```powershell
Get-ADUser -Identity john -Properties LockedOut,AccountExpirationDate,PasswordLastSet,whenChanged |
    Format-List Name,Enabled,LockedOut,AccountExpirationDate,SID,PasswordLastSet,whenChanged
```

<details>
<summary>Evidence 19 · Enabled is False and LockedOut is False on the controller.</summary>

![Disabled state](evidence/04-disable-enable/19-disabled-state.png)

</details>

I used `-Identity` to avoid confusing John with another display name. I requested both lockout and expiration because an account can be enabled and still fail either check. I kept the SID and password timestamp for the recovery comparison. The change time helped me locate the corresponding event. It does not describe the operation by itself.

DC01 reported `Enabled=False` and `LockedOut=False`. There was no expiration date. The password timestamp remained 27 December at 10:55:47.

## 2. I tested local access before ending the session

On CLIENT01 I edited the original desktop file, saved it and opened PowerShell in John's existing session.

```powershell
whoami
whoami /user
Get-Content (Join-Path ([Environment]::GetFolderPath('Desktop')) 'John-Domain-Logon-Test.txt')
```

<details>
<summary>Evidence 18 · The existing process shows John's SID and the saved line.</summary>

![Active session](evidence/04-disable-enable/18-active-session.webp)

</details>

`Get-Content` returned the line I had saved.

> This file was modified while my Active Directory account was disabled.

The text establishes which version I found later. The line itself is user-entered content. I relied on the directory check and the sequence of actions to establish the account state. The running process still had John's access token. Windows could evaluate local file permissions using that token. Running `whoami` showed the process identity and did not ask DC01 to authenticate John again.

An access token contains the user's SID and group information. For a new local file open Windows can compare the token with the file's permissions. A handle already opened with write access may also remain usable. My test establishes continued local access. It cannot tell me which file handles the editor reused.

In Lab 04 I created a **new** session while DC01 was unavailable using cached logon information. Here, DC01 was online and the session already existed. I made no inference about access to other network resources from this local file test.

## 3. I signed out and traced the rejection

I chose **Sign out** on CLIENT01, kept DC01 online and tried `LAB\john` with the existing password. Locking the screen would have kept the existing session open. Windows displayed the following message.

> Your account has been disabled. Please see your system administrator.

<details>
<summary>Evidence 20 · Windows gives the disabled-account message during a fresh sign-in.</summary>

![Sign in rejected](evidence/04-disable-enable/20-sign-in-rejected.webp)

</details>

I opened **Event Viewer → Windows Logs → Security → Filter Current Log**. On DC01 I filtered for `4725`. On CLIENT01 I used the local administrator to inspect `4625`. I entered the ID in **All Event IDs**, confirmed the filter and opened the matching row on the General tab. I checked **Computer**, the account fields and the time before interpreting the status. A filter only narrows the displayed records. It cannot recover an event that was never audited.

<details>
<summary>Evidence 21 · The Subject disabled the Target Account on DC01.</summary>

![Event 4725](evidence/04-disable-enable/21-event-4725.webp)

</details>

<details>
<summary>Evidence 22 · Type 2 and the disabled substatus explain the workstation rejection.</summary>

![Event 4625](evidence/04-disable-enable/22-event-4625.webp)

</details>

| Time | Where I looked | What the record established |
|---|---|---|
| 12:05:42 | DC01 · 4725 | `LAB\Administrator` disabled `LAB\john`. This matched `whenChanged`. |
| 12:20:27 | CLIENT01 · 4625 | John attempted an interactive sign-in, type 2. Status `0xC000006E` indicated an account restriction. Substatus `0xC0000072` identified the disabled account. |

In 4725, **Subject** identifies the operator and **Target Account** identifies John. In 4625 the local system submitted the request. I looked under **Account For Which Logon Failed** to find John. The NULL SID there did not mean his account had been deleted. I had already read the existing SID from DC01.

The controller recorded a successful administrative action and the workstation recorded a failed sign-in. Both audit outcomes fit the same sequence. Cached sign-in did not override the rejection.

The failed record showed `CLIENT01$` in Subject, workstation CLIENT01 and loopback address `127.0.0.1`. I read them alongside Logon Type 2. None of those fields identified a different remote computer. The account under investigation was still John.

**Would this same 4625 have to appear on DC01?** I would look first on the machine where the interactive session was requested. DC01 may record separate authentication events depending on the protocol and audit policy. I did not establish a matching controller authentication event for this attempt.

## 4. I enabled John and checked his file

On DC01 I used **John → Enable Account**, checked Enabled, LockedOut, SID, PasswordLastSet and whenChanged again and filtered Security for `4722,4725`. I signed out of LocalAdmin on CLIENT01, signed in as John and repeated the file check.

<details>
<summary>Evidence 23 · Enabled returns to True with the same SID and password timestamp.</summary>

![Enabled state](evidence/04-disable-enable/23-enabled-state.png)

</details>

<details>
<summary>Evidence 24 · The administrator enabled John at 12:38:31.</summary>

![Event 4722](evidence/04-disable-enable/24-event-4722.webp)

</details>

<details>
<summary>Evidence 25 · The later John session can read the previously saved line.</summary>

![Restored file](evidence/04-disable-enable/25-restored-file.webp)

</details>

Event 4722 recorded `LAB\Administrator` enabling John at 12:38:31. Both administrative events showed logon ID `0x668EB` on DC01. The SID and password timestamp matched the earlier values. John could read the text saved during the disabled period. I did not reset his password.

The two administrator events are 32 minutes and 49 seconds apart. The matching logon ID helps correlate them on DC01. I would not match that number to a session on CLIENT01. The file check confirmed access as John. Without a corresponding 4624 capture, I cannot verify the logon type of that later session.

## 5. I checked whether a lockout could occur

A different support question came next. What if a user remembers the correct password but has already made several mistakes? I checked the policy first on DC01. The first command reads the domain defaults. The second checks which fine-grained password policy, if any, applies to John. The third reads his current account data.

```powershell
Get-ADDefaultDomainPasswordPolicy |
    Format-List LockoutThreshold,LockoutDuration,LockoutObservationWindow
Get-ADUserResultantPasswordPolicy -Identity john
Get-ADUser -Identity john -Properties LockedOut,badPwdCount,LastBadPasswordAttempt,AccountLockoutTime |
    Format-List Name,Enabled,LockedOut,badPwdCount,LastBadPasswordAttempt,AccountLockoutTime
```

<details>
<summary>Evidence 26 · Both intervals are ten minutes while the threshold is zero.</summary>

![Default policy](evidence/05-policy/26-default-policy.png)

</details>

<details>
<summary>Evidence 27 · The counter is zero even though a previous failure has a timestamp.</summary>

![John counter](evidence/05-policy/27-john-counter.webp)

</details>

The default threshold was **0**, so the two ten-minute settings did not trigger a lockout. John had no fine-grained policy returned. His current counter was also zero, but his last recorded bad password was at 11:30:28. The later disabled-account rejection at 12:20:27 had not replaced it.

| What I read | How I interpreted it |
|---|---|
| LockoutThreshold | The number of counted failures needed for lockout. Zero disables this trigger under the applicable policy. |
| LockoutObservationWindow | The period without another counted failure after which a below-threshold sequence starts over. |
| LockoutDuration | How long an existing policy lockout lasts in the absence of an earlier unlock. |
| badPwdCount | The counter on the controller I queried. Counts can differ across controllers. |
| LastBadPasswordAttempt | The last recorded failure time, which can remain visible after the count clears. |
| AccountLockoutTime | A recorded lockout time. I check LockedOut as well when deciding whether the account is currently locked. |

For a hypothetical threshold of five and a ten-minute reset interval, four errors followed by twelve quiet minutes would leave the next error as the first in a new sequence. That example differs from both the domain default and the test policy below.

## 6. I isolated the second case

I wanted a limited test without changing John's policy or the domain default. A password settings object (PSO) can apply to an individual user or a global security group. The OU where I store the account does not select this policy.

In ADUC I used **Employees → IT Support → New → User** for **Lockout Test**. The account name was `LockoutTest`. For a repeat test, use an ordinary, enabled lab account with a unique password. Clear **User must change password at next logon** to avoid introducing another sign-in requirement. The account creation wizard is not shown in the evidence.

In Active Directory Administrative Center (`dsac.exe`) I opened **lab (local) → System → Password Settings Container**. It was empty.

<details>
<summary>Evidence 29 · The temporary account appears in IT Support.</summary>

![Test user](evidence/05-policy/29-test-user.webp)

</details>

<details>
<summary>Evidence 28 · ADAC lists no password settings objects at the start.</summary>

![Empty policy container](evidence/05-policy/28-empty-policy-container.webp)

</details>

In the Tasks pane under Password Settings Container I selected **New → Password Settings**, entered `PSO-Lockout-Lab` and assigned it directly to **Lockout Test** using **Add → Check Names**. The first capture shows the form before assignment. The next shows the selected user. I left **Protect from accidental deletion** selected and entered `Temporary account lockout policy for Active Directory lab testing.` in Description. I checked the name under **Directly Applies To** before saving. Precedence orders competing policies. In this directory I had only one PSO.

<details>
<summary>Evidence 30 · The initial policy form has a threshold of three and no assigned user.</summary>

![Policy form](evidence/05-policy/30-policy-form.webp)

</details>

<details>
<summary>Evidence 31 · Directly Applies To contains only Lockout Test.</summary>

![Direct assignment](evidence/05-policy/31-direct-assignment.webp)

</details>

| Field | My temporary lab setting |
|---|---|
| Precedence | 10 |
| Threshold | 3 counted failures |
| Reset counter after | 10 minutes |
| Lockout duration | 15 minutes |
| Other settings shown | Length 7, history 24, complexity on, reversible encryption off, minimum age 1 day, maximum age 42 days |

I recorded these settings to explain the test. They are not a production password policy recommendation. I checked the actual assignment before interpreting any sign-in results.

```powershell
Get-ADUserResultantPasswordPolicy -Identity LockoutTest |
    Format-List Name,Precedence,LockoutThreshold,LockoutDuration,LockoutObservationWindow
Get-ADUserResultantPasswordPolicy -Identity john
Get-ADDefaultDomainPasswordPolicy |
    Format-List LockoutThreshold,LockoutDuration,LockoutObservationWindow
```

<details>
<summary>Evidence 32 · The fine-grained policy is effective for LockoutTest while John returns no PSO.</summary>

![Effective policy](evidence/05-policy/32-effective-policy.png)

</details>

Only the test user returned the new policy in this comparison. The domain default remained zero. Placing someone in IT Support would not by itself assign this policy.

## 7. I compared the counter with the lockout event

On CLIENT01 I selected the test user for a controlled interactive sign-in. I used incorrect entries only for the disposable lab account. I paused to read the counter on DC01 before the threshold and repeated the same query when the workstation reported a lockout. I stopped at that point. I used the recorded counter because the number of prompts is a poor substitute for a controller's actual count.

> The referenced account is currently locked out and may not be logged on to.

```powershell
Get-ADUser -Identity LockoutTest -Properties LockedOut,badPwdCount,LastBadPasswordAttempt,AccountLockoutTime |
    Format-List Name,Enabled,LockedOut,badPwdCount,LastBadPasswordAttempt,AccountLockoutTime
```

<details>
<summary>Evidence 34 · The two samples show the transition from two to three counted failures.</summary>

![Counter comparison](evidence/06-lockout/34-counter-comparison.webp)

</details>

<details>
<summary>Evidence 33 · The workstation reports a locked account.</summary>

![Lockout message](evidence/06-lockout/33-lockout-message.webp)

</details>

<details>
<summary>Evidence 35 · CLIENT01 appears as the caller while DC01 records the lockout.</summary>

![Event 4740](evidence/06-lockout/35-event-4740.webp)

</details>

| Last bad password time | Counter | Enabled | LockedOut | Lockout time |
|---|---:|---|---|---|
| 14:15:24 | 2 | True | False | Empty |
| 14:16:31 | 3 | True | True | 14:16:31 |

On DC01 I filtered Security for `4740,4767`. Event 4740 matched the lockout time to the second. **Subject** showed SYSTEM and `DC01$`. **Account That Was Locked Out** identified `LAB\LockoutTest`. **Caller Computer Name** identified CLIENT01. For a recurring lockout I would start there and check for stale credentials in services, scheduled tasks or saved connections. The caller field alone cannot identify the responsible application.

### If the same account kept locking

I observed one controlled lockout. If another 4740 followed a confirmed unlock, I would compare the new time and caller with the previous event. On the named machine I would inspect Credential Manager, mapped drives, **Task Scheduler → task properties → General** and **Services → service properties → Log On** for references to the affected account. A regular interval might point towards an automated task. A saved password is only a hypothesis until the timing and related logs support it.

I would establish who owns the process before updating any stored credentials. If the caller were unfamiliar or many users were affected, I would preserve the records and escalate for investigation.

## 8. I unlocked the account and checked recovery

In ADUC I opened **Lockout Test → Properties → Account**, selected **Unlock account** and clicked **Apply**. I refreshed the Security log and repeated the user query. The checkbox shows the intended action. The subsequent event and query verify its effect. I then returned to CLIENT01 and used the test account's valid password.

<details>
<summary>Evidence 36 · The selected checkbox requests an unlock on the current controller.</summary>

![Unlock dialog](evidence/06-lockout/36-unlock-dialog.webp)

</details>

<details>
<summary>Evidence 37 · The Subject identifies the administrator who unlocked LockoutTest.</summary>

![Event 4767](evidence/06-lockout/37-event-4767.webp)

</details>

<details>
<summary>Evidence 38 · The counter clears but the last failure time remains visible.</summary>

![Unlocked state](evidence/06-lockout/38-unlocked-state.png)

</details>

<details>
<summary>Evidence 39 · The account reaches Welcome after the unlock.</summary>

![Welcome](evidence/06-lockout/39-welcome.webp)

</details>

Event 4767 identified `LAB\Administrator` at 14:18:48, just **2 minutes 17 seconds** after lockout. Without intervention, the 15-minute lockout would have ended at 14:31:31. The recorded operator and time confirmed a manual unlock. The counter returned to zero, `LockedOut` returned to False and the last bad password timestamp remained 14:16:31. The client reached **Welcome**. I have no desktop capture for this test account.

## 9. I removed the temporary objects

I removed the temporary policy and account after testing. To repeat the cleanup, open the test policy under **System → Password Settings Container → PSO-Lockout-Lab → Properties**, clear **Protect from accidental deletion**, save and delete only that PSO. In ADUC verify the account name under **Employees → IT Support** before deleting **Lockout Test**. The evidence below records the resulting directory state.

On DC01 I listed fine-grained policies, searched by the exact test account name and compared the default settings with my first capture. In a directory with other PSOs, I would expect those unrelated entries to remain.

```powershell
Get-ADFineGrainedPasswordPolicy -Filter *
Get-ADUser -Filter 'SamAccountName -eq "LockoutTest"'
Get-ADDefaultDomainPasswordPolicy |
    Format-List LockoutThreshold,LockoutDuration,LockoutObservationWindow
```

<details>
<summary>Evidence 40 · The first two searches return nothing and the default policy remains unchanged.</summary>

![Cleanup](evidence/06-lockout/40-cleanup.png)

</details>

The first two queries returned no matches. The default values were still 0, 10 minutes and 10 minutes. This verified directory cleanup. I did not check for removal of a local profile on CLIENT01.

[Microsoft event definitions](quick-reference.md#microsoft-references) · [Continue with the workstation move](practical-walkthrough.md#8-record-client01-before-the-move)
