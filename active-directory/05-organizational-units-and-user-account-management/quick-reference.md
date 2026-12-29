# Managing lab.test · Revision guide

[Overview](README.md) · [Walkthrough](practical-walkthrough.md) · [Account investigation](account-investigation.md)

## Read the directory tree

<details>
<summary>1. Why did I reuse John and CLIENT01 from Lab 04?</summary>

I needed a known user, an existing local profile and a working machine trust. Recreating them would have removed the identifiers and file I wanted to compare.

</details>

<details>
<summary>2. What did I gain by enabling Advanced Features?</summary>

I could inspect Object and Attribute Editor in ADUC. The view exposed metadata already stored in the directory. It gave me no additional administrative rights.

</details>

<details>
<summary>3. Which of the three default locations is an OU — Users, Computers or Domain Controllers?</summary>

Domain Controllers. Users and Computers are default containers. The Type column and the parent components in a DN let me distinguish them.

</details>

<details>
<summary>4. Why create Workstations when Computers already holds computers?</summary>

I can link a GPO directly to Workstations. A computer in the default Computers container can still receive domain policy, but that container cannot take its own direct GPO link.

</details>

<details>
<summary>5. Can a member server appear in Computers?</summary>

Yes. The location of a newly joined machine depends on how its account was created and the configured destination. I kept DC01 in Domain Controllers.

</details>

<details>
<summary>6. Does creating an OU called Groups create a security group?</summary>

No. It creates a place to organise objects. I would create a security group separately and assign permissions to that principal.

</details>

<details>
<summary>7. Can an OU have permissions if it has no account SID?</summary>

Yes. Permissions on the OU govern who can administer it. An OU cannot stand in for a security group on a file access control list.

</details>

<details>
<summary>8. Does protecting Employees protect every individual user from deletion?</summary>

No. The option helps prevent accidental deletion of the protected object. I must check the rights and protection on individual children separately. Protection also provides no backup.

</details>

<details>
<summary>9. What do top, organizationalUnit and an unset attribute tell me?</summary>

The class hierarchy describes the type of object. An unset optional attribute has no stored value. The schema defines which fields the object can have.

</details>

<details>
<summary>10. How do I read OU=Finance,OU=Employees,DC=lab,DC=test?</summary>

The first component is the relative distinguished name. Finance sits directly under Employees in lab.test. The canonical form is `lab.test/Employees/Finance`.

</details>

<details>
<summary>11. Can two OUs both be named Finance?</summary>

Yes, under different parents. They have distinct DNs and GUIDs. Two identical OU relative names cannot share a parent.

</details>

<details>
<summary>12. What happened when I queried the Employees DN during the rename?</summary>

The old DN failed. The saved GUID located Staff and the new DN returned it too. The creation time matched. A failed path alone cannot establish deletion.

</details>

<details>
<summary>13. Would renaming Employees also change John's DN under Finance?</summary>

Yes. His full DN includes every parent along the path. His own common name could remain John throughout.

</details>

<details>
<summary>14. Do the original and current USNs identify the OU across controllers?</summary>

No. They reflect change sequencing on a controller. I used the object GUID for identity and the time fields to place changes in context.

</details>

<details>
<summary>15. Would an Employees user policy reach IT Support? Would a Finance link reach HR?</summary>

Under ordinary inheritance and applicable filtering, Employees can reach all three children. A Finance link cannot travel sideways to HR. I did not apply these example GPOs.

</details>

## Follow John from Users to Finance

<details>
<summary>16. How did moving John to Finance change his distinguished name?</summary>

I replaced the parent path `CN=Users` with `OU=Finance,OU=Employees` by moving John. The leaf stayed `CN=John` and the domain stayed `DC=lab,DC=test`.

</details>

<details>
<summary>17. Which values identify John when the path changes?</summary>

The GUID identifies the directory object. His SID identifies the security principal. Both remained constant during this move within lab.test.

</details>

<details>
<summary>18. Would recreating John with the same sign-in name restore his permissions?</summary>

A new account gets a new SID and GUID even if I reuse the name. Direct permissions for the old SID and its profile association do not automatically transfer.

</details>

<details>
<summary>19. Can a user belong to Finance and an IT project simultaneously?</summary>

John has one immediate parent OU. He can belong to several groups, so project access can be granted without moving him between departments.

</details>

<details>
<summary>20. What did PrimaryGroupID 513 and the membership output show?</summary>

513 identified Domain Users as John's primary group in this domain. The membership query returned Domain Users before and after the move. No Finance membership appeared.

</details>

<details>
<summary>21. Would moving John into Finance give him Modify permission on a share?</summary>

The move alone grants no such permission. I would check relevant group membership, share permissions and NTFS permissions. I did not test a Finance share here.

</details>

<details>
<summary>22. If Helpdesk has reset rights delegated only over Finance, what could a move to HR change?</summary>

Inherited authority over the user could change. I would check effective permissions at the new location. Existing group membership alone does not establish who can reset the account.

</details>

<details>
<summary>23. Which identity should I use to check John's desktop?</summary>

I use an ordinary PowerShell process as John. A shell launched with LocalAdmin credentials would describe LocalAdmin and resolve that user's desktop.

</details>

<details>
<summary>24. Why check whoami /user as well as whoami /upn?</summary>

The UPN is a sign-in name. The SID from `whoami /user` can be matched against the complete directory SID even if names change.

</details>

<details>
<summary>25. Would the same user automatically see this file on CLIENT02?</summary>

No. The account can authenticate elsewhere if permitted, but this test file was in a local profile. Synchronisation or redirection would need separate configuration.

</details>

<details>
<summary>26. Would I create John again on a second writable controller in lab.test?</summary>

AD replicates the same domain object. I would check replication before attempting to create anything. I used only DC01 here.

</details>

## Read employee attributes and predict search results

<details>
<summary>27. Why was Department empty immediately after the move?</summary>

The parent path and employee attributes are independent. I saved the department later on the Organization tab.

</details>

<details>
<summary>28. Where did I set Description, Office, Job Title and Company?</summary>

General held Description and Office. Organization held Job Title, Department and Company. I verified the resulting values with `Get-ADUser`.

</details>

<details>
<summary>29. Does Dublin in Office determine the client's AD site?</summary>

No. Office describes the employee. Site discovery normally uses the client's network and configured subnet mappings.

</details>

<details>
<summary>30. Does the E-mail field create a mailbox or change the UPN?</summary>

No. A contact address can differ from the sign-in name. Mailbox provisioning is a separate operation.

</details>

<details>
<summary>31. Does setting Manager grant password reset rights?</summary>

No. The manager link contributes to the reverse Direct Reports relationship. Administrative permission requires appropriate rights.

</details>

<details>
<summary>32. When would I use Identity, Filter, SearchBase and Properties?</summary>

I use Identity for a known object, Filter for matching criteria, SearchBase for the starting location and Properties for extra returned fields.

</details>

<details>
<summary>33. Why might a matching user have no visible Department column?</summary>

The filter can evaluate an attribute outside the default output. Request `-Properties Department` and include it in the displayed fields.

</details>

<details>
<summary>34. What was the observed Finance search result?</summary>

Only John appeared, with Department Finance, title Finance Assistant and office Dublin. Ahmed and Mohamed belong to the following exercise.

</details>

## Three employees in a hypothetical directory

| User | OU | Department |
|---|---|---|
| John | Finance | Finance |
| Ahmed | Finance | Empty |
| Mohamed | HR | Finance |

<details>
<summary>35. Which users have Finance in the Department field across the domain, and how many are there?</summary>

John and Mohamed, two. Ahmed's location cannot supply the missing attribute. Mohamed's HR location does not exclude him from a domain-wide search.

</details>

<details>
<summary>36. Who matches an unrestricted user search starting at the Finance OU?</summary>

John and Ahmed. The search starts under Finance and accepts all users there. Mohamed is outside that subtree.

</details>

<details>
<summary>37. Can I combine both criteria? Which employee remains?</summary>

Yes. Keep the Finance search base and replace the wildcard with the Department filter. Only John meets both requirements.

</details>

<details>
<summary>38. What if Finance has a nested Payroll OU?</summary>

The default subtree search includes descendants. Use `-SearchScope OneLevel` for direct children only.

</details>

## Separate account state from session state

<details>
<summary>39. How would I temporarily suspend John’s access for one week?</summary>

Disable the existing account and arrange an authorised re-enable on the return date. Disabling alone does not schedule an automatic return.

</details>

<details>
<summary>40. Does disabling remove the SID, memberships or profile?</summary>

The SID and memberships remain associated with the account. The local profile remains on CLIENT01. I directly compared the SID and file in this exercise.

</details>

<details>
<summary>41. Does John need a new account or password on his return?</summary>

He can reuse the same enabled account and valid password if no other restriction applies. My password timestamp stayed unchanged.

</details>

<details>
<summary>42. Which setting fits a contract ending on 31 January 2027?</summary>

Choose Account expires, End of 31 January 2027 if that is the last permitted day. Verify the cutoff and time zone. Expiration leaves the object in AD.

</details>

<details>
<summary>43. Could Password never expires override account expiration?</summary>

No. Password age and the account's permitted lifetime are separate restrictions.

</details>

<details>
<summary>44. Was the grey January date on John's Account tab effective?</summary>

No. Never was selected and the directory returned no account expiration date.

</details>

<details>
<summary>45. Does whoami prove that DC01 still accepts John?</summary>

It identifies the current process. The process could display John's name while DC01 reported Enabled False.

</details>

<details>
<summary>46. Does Windows contact DC01 for each local file open?</summary>

Local access checks can use a process access token and the file's permissions. The DNS cache and machine password do not decide John's file access.

</details>

<details>
<summary>47. How could John still save a local file after I disabled his account?</summary>

The process already had an authenticated security context. I verified the directory state separately and tried a new sign-in.

</details>

<details>
<summary>48. How did John's open session differ from the cached logon in Lab 04?</summary>

In Lab 04 a new desktop session was created while DC01 was unavailable. Here an existing session continued with DC01 online. A new online sign-in then failed.

</details>

<details>
<summary>49. Can cached information override an explicit online refusal?</summary>

It did not override DC01's refusal. I distinguish an unavailable controller from a reachable controller rejecting the account.

</details>

<details>
<summary>50. What happened when John signed out and tried to sign back in while his account was disabled?</summary>

Windows said the account had been disabled. The message and the 4625 substatus agreed. A password reset would have left Enabled False.

</details>

<details>
<summary>51. Did the failed sign-in remove the file or lock the account?</summary>

The file survived. LockedOut remained False in the observed account checks. A disabled-account refusal does not establish a bad password.

</details>

<details>
<summary>52. Would disabling John also prevent CLIENT01\LocalAdmin from signing in?</summary>

No. CLIENT01 validates that local account against its own account database. Disabling John in the domain does not disable a separate local account.

</details>

<details>
<summary>53. How would I handle an immediate requirement to stop workstation use?</summary>

I would coordinate authorised session termination or endpoint controls and check remote sessions. A domain disable alone left the existing desktop usable. Forced sign-out can lose unsaved work.

</details>

## Interpret the Security logs

<details>
<summary>54. Where did I find 4725 and who performed the action?</summary>

DC01 recorded the domain account change. Subject identified LAB\\Administrator and Target Account identified John.

</details>

<details>
<summary>55. Where did I find the interactive failure and what did type 2 mean?</summary>

CLIENT01 recorded 4625 for a local interactive sign-in. Separate controller authentication records may exist. I would not require a duplicate 4625.

</details>

<details>
<summary>56. Why did event 4625 list CLIENT01$ under Subject when John tried to sign in?</summary>

The local system submitted the request. Account For Which Logon Failed names John. A NULL SID in that record does not establish that the account was deleted.

</details>

<details>
<summary>57. What did 0xC000006E and 0xC0000072 tell me?</summary>

The first indicated an account restriction. The substatus identified a disabled account. I matched the time and username before interpreting the codes.

</details>

<details>
<summary>58. How can Audit Success and Audit Failure both be correct?</summary>

The administrative disable succeeded on DC01. The later sign-in failed on CLIENT01. Each record describes its own operation.

</details>

<details>
<summary>59. Which record confirmed re-enabling? Was that a successful logon event?</summary>

4722 identified the enable operation. I used John's subsequent file check for evidence of the session. A successful logon would have its own 4624.

</details>

<details>
<summary>60. What would I check if an expected event were missing?</summary>

I would verify the computer, log, time range, filter, retention and relevant success or failure audit setting. Enabling auditing later cannot recreate old records.

</details>

## Decide whether to enable, unlock or reset

<details>
<summary>61. Mohamed mistypes a password repeatedly. What would I check first?</summary>

Check Enabled and LockedOut independently and inspect the effective policy. If the threshold was reached, the account could be locked while enabled.

</details>

<details>
<summary>62. What does a LockoutThreshold of zero mean?</summary>

That policy does not trigger automatic lockout from bad password attempts. The value describes the rule. The current count is badPwdCount.

</details>

<details>
<summary>63. What if John makes four errors, then waits twelve minutes under a five-attempt threshold and ten-minute reset rule?</summary>

Assuming no intervening failures, the next error starts a new sequence. The fourth attempt had not locked the account.

</details>

<details>
<summary>64. Are the reset window and lockout duration interchangeable?</summary>

The reset window governs the count before lockout. Duration governs how long an existing lockout lasts without earlier intervention.

</details>

<details>
<summary>65. Why did I query both John and the domain default?</summary>

A fine-grained policy can override the default for an individual. No resultant PSO was returned for John, so I examined the default.

</details>

<details>
<summary>66. Does placing a user inside IT Support assign the PSO?</summary>

No. I assigned the PSO directly to LockoutTest. A global security group is another supported target.

</details>

<details>
<summary>67. Which settings applied to LockoutTest?</summary>

PSO-Lockout-Lab had precedence 10, threshold 3, reset interval 10 minutes and duration 15 minutes. I verified the resultant policy after saving.

</details>

<details>
<summary>68. What changed between 14:15:24 and 14:16:31?</summary>

The counter rose from two to three. LockedOut became True and AccountLockoutTime appeared. Enabled remained True.

</details>

<details>
<summary>69. Which machine recorded 4740 and which one was the caller?</summary>

DC01 recorded the lockout. CLIENT01 appeared under Caller Computer Name. That field alone cannot identify the responsible application.

</details>

<details>
<summary>70. Why did I choose Unlock Account instead of Enable Account or Reset Password?</summary>

The test user was already enabled. Unlocking addressed the recorded condition. A user who knows the valid password does not automatically need a reset.

</details>

<details>
<summary>71. How did I distinguish a manual unlock from a timeout?</summary>

4767 named the administrator at 14:18:48, only 2 minutes 17 seconds after the lockout. The configured duration was 15 minutes.

</details>

<details>
<summary>72. Can a zero counter coexist with a last failure time?</summary>

Yes. After unlock the counter was zero, LockedOut was False and the last failure still read 14:16:31.

</details>

<details>
<summary>73. What would I investigate if the next lockout followed immediately?</summary>

Compare the new 4740 caller and time. Check saved connections, scheduled tasks, services and other devices for old credentials. Escalate unexplained activity. I would need evidence before attributing a cause.

</details>

<details>
<summary>74. What did cleanup establish? What did it leave open?</summary>

No test user or PSO appeared in the directory queries. The domain default remained unchanged. I did not verify deletion of any local test profile.

</details>

## Move a computer and verify trust

<details>
<summary>75. What were the exact paths before and after the move?</summary>

I compared `CN=CLIENT01,CN=Computers,DC=lab,DC=test` with `CN=CLIENT01,OU=Workstations,DC=lab,DC=test`.

</details>

<details>
<summary>76. What happened to the computer SID and GUID?</summary>

The SID still ended in 1106 and the entire GUID matched. John had a separate user RID of 1107.

</details>

<details>
<summary>77. What evidence did I have about the machine password after the move?</summary>

PasswordLastSet stayed at 27 December 09:20:41. The same-domain move did not require a password reset. The timestamp does not expose the password.

</details>

<details>
<summary>78. Why check the secure channel if PartOfDomain already says True?</summary>

Membership is local configuration. The secure channel test checks the working relationship with the domain. Both returned True after the move.

</details>

<details>
<summary>79. Did I need a restart or rejoin for this move?</summary>

Neither was required for the move. Particular policy settings may have their own refresh or restart requirements.

</details>

<details>
<summary>80. Could a workstation USB policy apply while John remains in Finance?</summary>

Yes, if its computer settings apply to CLIENT01 through Workstations and the filters permit it. This was hypothetical.

</details>

<details>
<summary>81. Would moving CLIENT01 to Servers install Windows Server or roles?</summary>

No. The object would move and applicable policies could change. Operating system installation and role deployment are separate actions.

</details>

<details>
<summary>82. Will the next computer automatically join Workstations?</summary>

Moving one object did not redirect the default computer location. I would check how the next account is created.

</details>

## Read-only command reminders

| Question | Where I check | Command and interpretation |
|---|---|---|
| Which object is this? | DC01 | `Get-ADUser -Identity john -Properties Department` returns the user and extra field. Compare the DN, SID and GUID. |
| Which groups are returned? | DC01 | `Get-ADPrincipalGroupMembership -Identity john` lists memberships. Check resource permissions separately. |
| Is the account blocked? | DC01 | `Get-ADUser john -Properties LockedOut,AccountExpirationDate,PasswordExpired` adds independent checks to Enabled. |
| Which rule applies? | DC01 | `Get-ADUserResultantPasswordPolicy john` checks for a PSO. If none applies, read `Get-ADDefaultDomainPasswordPolicy`. |
| Whose process is this? | CLIENT01 as John | `whoami /user` shows the current SID. It cannot verify current directory state. |
| Where is the machine? | DC01 | `Get-ADComputer CLIENT01 -Properties PasswordLastSet` gives the DN and last password time. |
| Is trust working? | CLIENT01, elevated | `Test-ComputerSecureChannel -Verbose` tests the member's channel without requesting a repair. |

## Microsoft references

- [Object names and identities](https://learn.microsoft.com/en-us/windows/win32/ad/object-names-and-identities) · [Get-ADUser](https://learn.microsoft.com/en-us/powershell/module/activedirectory/get-aduser) · [Test-ComputerSecureChannel](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/test-computersecurechannel)
- [Fine-grained password policies](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/get-started/adac/fine-grained-password-policies) · [Account lockout threshold](https://learn.microsoft.com/en-us/windows/security/threat-protection/security-policy-settings/account-lockout-threshold)
- [4725](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4725) · [4625](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4625) · [4722](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4722) · [4740](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4740) · [4767](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4767)
