# Why did John's first password change fail?

[Lab overview](README.md) · [Practical walkthrough](practical-walkthrough.md) · [Revision questions](quick-reference.md)

I reached this point at step 10, immediately after creating John under Users on DC01. I ran into this problem while preparing John's first sign-in on CLIENT01. I could reset his password on DC01, but when I required him to choose his own password, Windows told me the username or password was incorrect. **Which password was Windows rejecting?**

I kept the original failure, a temporary workaround and a successful repeat of the original workflow as separate checkpoints. This was an issue I encountered during the build.

## Stage 1. Identify where the sign-in stopped

I signed in as `LAB\john` with the password I had assigned in Active Directory Users and Computers. Windows displayed the expected first-logon message.

![Windows requires a password change before sign-in](evidence/04-password/01-change-required.webp)

I selected **OK**. In the first field I used the current administrator-defined password. I entered another password twice below it. I checked the account prefix because a local account with the same name would have been a different identity.

![LAB account and the three masked fields](evidence/04-password/02-change-form.webp)

After I submitted the form, Windows displayed the following message.

![The user name or password is incorrect](evidence/04-password/03-sign-in-error.webp)

### Would another administrator reset solve the problem?

I reset John's password on DC01. The behaviour persisted while I required a change. Clearing that option let John reach the desktop using the administrator-defined value.

![John signed in after the temporary workaround](evidence/03-user/04-temporary-workaround.webp)

I now knew that I could open a session as John. I still had no evidence that the password I had proposed at the change screen was acceptable. Leaving the option clear would also leave the user working with a password known to the administrator.


<details>
<summary>Did opening the desktop after clearing the requirement validate the replacement password?</summary>

John used the administrator-defined password. The proposed replacement had not been tested by that successful sign-in.

</details>


<details>
<summary>Why check DC01 when the error appeared on CLIENT01?</summary>

The domain controller processed the domain account change. I use CLIENT01 to establish what desktop session was created and DC01 to inspect the directory request.

</details>

## Stage 2. Read the right event on the right computer

On DC01 I opened **Event Viewer → Windows Logs → Security → Filter Current Log** and entered `4723,4724,4771,4776`. I compared the account, time and outcome before accepting an event as evidence.

| ID | Question I use it to answer |
|---|---|
| 4724 | Who attempted to reset another account's password? |
| 4723 | Who attempted a password change, and which account was the target? |
| 4771 | Did Kerberos pre-authentication fail? What failure code was recorded? |
| 4776 | Whose credentials were validated using NTLM, from which workstation and with what status? |
| 4768 | What happened when the client requested a Kerberos ticket-granting ticket? I added this to the next filter. |

![Successful administrator reset for John on DC01](evidence/04-password/04-reset-4724.webp)

At 09:49:12 on 27 December, **Subject** was `LAB\Administrator` and **Target Account** was `LAB\john`. The result was Audit Success. This confirmed an administrator reset. A separate 4776 I examined concerned Administrator on DC01 on 21 December and returned `0x0`. I excluded it because the account and date did not match.

![Initial filtered Security view showing successful operations](evidence/04-password/05-initial-events.png)


<details>
<summary>Which operation does 4724 describe and how does 4723 differ?</summary>

I saw the administrator reset John's password in 4724. In the failed 4723, John was both subject and target. I read the audit result as well as the event number.

</details>


<details>
<summary>Is 4776 the event for a user changing a password?</summary>

It records NTLM credential validation. I look for 4723 for the change itself and correlate any relevant 4776 or Kerberos 4771 by account and time.

</details>

### Why did the failed attempts appear to be missing?

I had reproduced a visible error several times. Before drawing conclusions from an empty search for failures, I checked what DC01 was configured to record. I ran these read-only commands in elevated PowerShell on DC01.

```powershell
auditpol /get /subcategory:"User Account Management"
auditpol /get /subcategory:"Credential Validation"
auditpol /get /subcategory:"Kerberos Authentication Service"
```

![All three effective audit settings initially showed Success](evidence/04-password/06-audit-settings.png)

All three showed **Success**. The success of a reset was visible while failure auditing for these categories was disabled. Enabling it could help me observe the next attempt. It could not reconstruct earlier events.

I made the following change on my lab controller. I retained success auditing. On a centrally managed controller I would first check which Group Policy controls these settings.

```powershell
auditpol /set /subcategory:"User Account Management" /failure:enable
auditpol /set /subcategory:"Credential Validation" /failure:enable
auditpol /set /subcategory:"Kerberos Authentication Service" /failure:enable
```

The same `/get` commands can be used to check for **Success and Failure**. The later captures confirm that failure events were recorded for the change and Kerberos request. I did not capture a separate failed NTLM validation for John.


<details>
<summary>Would Success-only auditing show a failed 4723? Can enabling it later recover old failures?</summary>

Failure collection must be active when the event occurs. I enabled it and repeated the test. An empty failure search alone cannot demonstrate that every attempt succeeded.

</details>


<details>
<summary>Why would success-only auditing matter to a security analyst?</summary>

A successful reset could appear normal while repeated rejected changes remain invisible. I would check effective auditing, the time range and the matching account before interpreting a gap.

</details>

## Stage 3. Reproduce the failure and order the events

For the repeat test I used the reset configuration shown below. The account showed **Unlocked** and the first-logon requirement was selected. I used the most recently assigned password as the current password.

![Reset dialog with the change requirement selected](evidence/04-password/07-reset-options.png)

On CLIENT01 I recorded the three screens in order. The point at which the message appeared helped me associate it with the correct request.

![John receives the required change prompt](evidence/04-password/08-retry-prompt.webp)

![John submits the old password and a proposed replacement](evidence/04-password/09-retry-form.webp)

![The same generic message after submission](evidence/04-password/10-retry-error.webp)

I refreshed Security on DC01 with `4723,4724,4768,4771,4776`. In **Details → XML View**, I used the record IDs and fractional timestamps to order the two entries displayed at 10:29:26.

| Time on 27 December 2026 | Record | Event | What I learned |
|---|---|---|---|
| 10:28:54.850 | 36137 | 4768, failure, `0x17` | The request from `192.168.100.21` encountered a password that required changing. |
| 10:29:26.670 | 36147 | 4768, success, `0x0` | A Kerberos request for John succeeded. |
| 10:29:26.673 | 36148 | 4723, failure | John attempted to change his own password. The change failed. |

![First Kerberos request from CLIENT01 during the forced change](evidence/04-password/11-kerberos-failure.webp)

The first result, `KDC_ERR_KEY_EXPIRED`, fitted the prompt. I would have looked for a different explanation if the client address or username had pointed to another machine or account.

![Successful request for John from the same client](evidence/04-password/12-kerberos-success.webp)

The second request succeeded about three milliseconds before the change failure. It established a successful Kerberos operation, but did not prove the proposed password was accepted.

![Audit Failure with John as both subject and target](evidence/04-password/13-change-failure.webp)

In 4723 I found the same SID ending in 1107 in both fields. That was the difference from the earlier 4724. The XML contained no field identifying the individual policy rule that had rejected the change.


<details>
<summary>Did Kerberos result 0x17 prove that John mistyped the password?</summary>

It indicated an expired key, consistent with the forced change. A later successful request preceded the failed change. Error 1325 gave more detail about the proposed password.

</details>

## Stage 4. Check the rules that applied to John

I inspected the default policy, looked for a fine-grained password policy and checked the account flags on DC01.

```powershell
Get-ADDefaultDomainPasswordPolicy |
    Format-List ComplexityEnabled,MinPasswordLength,MinPasswordAge,
        MaxPasswordAge,PasswordHistoryCount,LockoutThreshold

Get-ADUserResultantPasswordPolicy -Identity john

Get-ADUser -Identity john -Properties PasswordLastSet,PasswordExpired,
    PasswordNeverExpires,CannotChangePassword,LockedOut,pwdLastSet |
    Format-List Name,Enabled,LockedOut,CannotChangePassword,
        PasswordNeverExpires,PasswordExpired,PasswordLastSet,pwdLastSet
```

![Default domain policy, empty resultant policy output and John's account state](evidence/04-password/14-policy.png)

| Setting | My result | How I interpreted it |
|---|---|---|
| ComplexityEnabled | True | I needed to check the account name and character categories as well as length. |
| MinPasswordLength | 7 | A longer value can still fail another requirement. |
| MinPasswordAge | 1 day | The forced next-logon change allows the user to replace the administrator-defined password immediately. I left the age unchanged. |
| MaxPasswordAge | 42 days | The first-logon prompt was explicitly required. It did not mean 42 days had elapsed. |
| PasswordHistoryCount | 24 | History belongs to the individual account. |
| LockoutThreshold | 0 | This policy had no automatic lockout threshold. I also checked John's actual state. |

The resultant policy command returned no separate policy or error. John was enabled and unlocked. Both CannotChangePassword and PasswordNeverExpires were False. PasswordExpired was True and PasswordLastSet was blank. Setting `pwdLastSet` to zero is how AD normally marks this requirement. My first screenshot stops before the raw value, so I cannot report a measured zero.

### Could the password be long enough and still fail?

Yes. With the built-in complexity rule enabled I checked for at least three categories among uppercase, lowercase, digits, non-alphanumeric characters and other qualifying Unicode alphabetic characters. The rule also checks the account name and qualifying parts of the display name. Changing the case of `john` does not avoid the name check.

I had used a candidate containing John. I had also tried a value used for another account. Only the first observation establishes a specific violation. Sharing a password between accounts is unsafe, but John's history does not compare his proposed value against the administrator's history. A rejected candidate does not become an accepted historical password merely because I typed it.


<details>
<summary>If the minimum is seven, is a twelve-character password always acceptable?</summary>

Length is one condition. A long candidate containing the account name John still fails the built-in name check, even with mixed case. I also check complexity categories and history.

</details>


<details>
<summary>Can John reuse an administrator's password? What about a rejected attempt?</summary>

History applies to John's own previous passwords. A rejected candidate never became his password. Reusing privileged credentials across accounts is unsafe even when the policy permits it.

</details>


<details>
<summary>What would CannotChangePassword True and a required change mean together?</summary>

If both restrictions were effective the user would have to complete an operation they could not perform. I would check the account and permissions. John showed False for CannotChangePassword.

</details>


<details>
<summary>What does pwdLastSet zero mean? Does a one-day minimum force a wait here?</summary>

With expiry enabled, zero signals a required change. The forced change can occur immediately. After success I saw a non-zero raw value and PasswordExpired False.

</details>

## Stage 5. Get a clearer error and return to the original screen

On DC01 I used the prompted form of the command in my administrative lab session. I omitted `-Reset` so that it asked for the current password as well as the new value and confirmation. **This changes the password if accepted.** I kept all values out of the command line.

```powershell
Set-ADAccountPassword -Identity john
```

![Two rejected changes with ActiveDirectoryServer 1325 and the next prompt](evidence/04-password/15-error-1325.webp)

Two attempts returned `ADPasswordComplexityException`, error 1325. The message identified length, complexity or history as the relevant group of restrictions. The third prompt alone told me nothing about its result. I queried the account again.

```powershell
Get-ADUser -Identity john -Properties PasswordLastSet,PasswordExpired,pwdLastSet |
    Format-List Name,PasswordExpired,PasswordLastSet,pwdLastSet
```

![PasswordExpired False and password set at 10:49:14](evidence/04-password/16-password-set.webp)

At 10:49:14, PasswordLastSet had a timestamp and the raw value was non-zero. I still needed to test the original interface as John. I repeated the required change on CLIENT01 with a fresh compliant value and received [Your password has been changed](evidence/03-user/05-change-confirmed.webp). I verified the [signed-in account and profile](evidence/03-user/06-online-identity.webp).

**Resolution.** The forced change worked without relaxing the domain policy. A candidate containing the account name violated complexity. The evidence does not establish a history violation or the exact cause of every earlier rejection. I recorded the audit change separately because it improved visibility and did not alter password acceptance.


<details>
<summary>Which detail closed the incident?</summary>

The restriction error narrowed the cause. The account timestamp confirmed an accepted password. [The successful change on the original screen](evidence/03-user/05-change-confirmed.webp) verified the workflow that had failed.

</details>

[Continue with the workstation identity check](practical-walkthrough.md#11-compare-johns-identity-with-localadmin)

## Microsoft references

[Password change event 4723](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4723) · [Password reset event 4724](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4724) · [Kerberos event 4768](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4768) · [Minimum age](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/security-policy-settings/minimum-password-age) · [Complexity](https://learn.microsoft.com/en-us/windows/security/threat-protection/security-policy-settings/password-must-meet-complexity-requirements) · [Prompted password changes](https://learn.microsoft.com/en-us/powershell/module/activedirectory/set-adaccountpassword)
