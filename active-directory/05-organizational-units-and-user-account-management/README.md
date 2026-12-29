# 05. Organizational Units and User Account Management

In [Domain Join](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/active-directory/04-domain-join), I gave John a domain account and set up CLIENT01 as his workstation. John could sign in and open `John-Domain-Logon-Test.txt` on his desktop. In Active Directory, John was still in `Users` and CLIENT01 was in `Computers`. Nothing in that layout told me where to manage Finance staff or where to apply a workstation policy.

**Could I reorganize both accounts without disrupting John's desktop or the workstation's relationship with the domain?** I also wanted to see what happened if I disabled John's account while he was still working.

[Follow the lab with screenshots](practical-walkthrough.md) · [Investigate a blocked sign-in](account-investigation.md) · [Review the questions](quick-reference.md)

## What I started with

| System | Role in my lab |
|---|---|
| DC01 · `192.168.100.11` | My domain controller and DNS server for `lab.test`. I managed the directory here and used PowerShell to compare account properties. |
| CLIENT01 · `192.168.100.21` | Windows 11 Pro workstation. I used John's session to check his desktop and a local administrator to read the Security log after John could no longer sign in. |
| `LAB\john` | Existing domain user with RID `1107`. I kept his original account throughout the exercise. |
| `LAB\CLIENT01$` | Computer account with RID `1106`. I checked its secure channel separately from John's sign-in. |

I kept both virtual machines on the host-only network from Lab 04. CLIENT01 used DC01 for DNS. The previous exercise had ended with the controller available again, so I could test an online sign-in and compare it with the cached sign-in I had already seen. I kept the desktop file so I could check whether an edit made in one session survived into the next.

## 1. Where would I manage Finance staff?

On DC01 I opened Active Directory Users and Computers (ADUC). I enabled **View → Advanced Features** and read the **Type** column. `Users` and `Computers` were containers. `Domain Controllers` was an organizational unit (OU), even though all three appeared as folders. A member server can also appear in `Computers`. DC01 had its own place because of its role as a domain controller.

That distinction mattered for my design. I can link a Group Policy Object (GPO) directly to an OU. Users and computers in the default containers can still receive domain policies. I cannot link a GPO directly to either default container. I left DC01 in its existing OU and started with the people who would use the workstations.

I considered three requests that might arrive together when someone joins Finance.

| Request | What would control the result? |
|---|---|
| Let a support team reset passwords for Finance users | Permissions delegated over the relevant objects in the Finance OU |
| Give the employee permission to modify a departmental folder | Membership of an appropriate security group and the permissions on the share and files |
| Apply a desktop setting to Finance staff | An applicable user policy, for example one linked to Finance |

I needed an OU for the administrative structure. A user has one immediate parent in the directory and can belong to many security groups. That lets someone work on a second project without having to leave their department. I used these requests to plan the structure. I did not configure those rights here.

## 2. Could I still find Employees after a rename?

I selected the domain itself and created [Employees](evidence/01-structure/02-create-employees.webp) with accidental deletion protection selected. In the [Object tab](evidence/01-structure/03-object-properties.webp) I saw the same path I would follow in the console, `lab.test/Employees`. The [Attribute Editor](evidence/01-structure/04-attribute-editor.webp) showed how AD described the object. Its class included `organizationalUnit`, its name was Employees and it already had a unique identifier.

The PowerShell view read in the opposite direction. In `OU=Employees,DC=lab,DC=test`, the first part names the OU relative to its parent. The two domain components take me back to the root. I wanted to know which value I could put in an inventory and still use after a reorganisation.

Before adding any departments, I renamed `Employees` to `Staff`. PowerShell returned *Directory object not found* when I supplied the original distinguished name (DN). Using the GUID I had recorded before the rename brought back `Staff` immediately.

| What I compared | Before | After |
|---|---|---|
| DN | `OU=Employees,DC=lab,DC=test` | `OU=Staff,DC=lab,DC=test` |
| Created on 28 December 2026 | 10:36:26 | 10:36:26 |
| Last changed | 10:36:26 | 10:55:17 |
| Protection from accidental deletion | True | True |

The GUID stayed `ea1a7c4d-db59-43c6-83a7-3a54a6301627`. I restored the name `Employees` and created Finance, HR and IT Support beneath it. The failed lookup taught me to check for a rename or move before concluding an object was deleted.

[Compare the two names and the GUID](practical-walkthrough.md#2-rename-the-ou-and-find-it-again)

A script that stores an entire DN also depends on every parent in that path. If I renamed Employees again with Finance underneath it, the full path to John would change even if I left his own name untouched. I ran the rename test before adding the children so that only one name was in question.

## 3. What did moving John actually change?

On DC01 I selected John in Users and chose **Move → Employees → Finance**. I recorded the same properties at three points on 28 December 2026.

| Property | [Before the move](evidence/02-user-move/09-john-before.webp) | [Immediately afterwards](evidence/02-user-move/10-john-after.webp) | [After editing the employee record](evidence/03-attributes/15-employee-details.webp) |
|---|---|---|---|
| Parent | `CN=Users` | `OU=Finance,OU=Employees` | `OU=Finance,OU=Employees` |
| Department | Empty | Empty | Finance |
| SID ending | 1107 | 1107 | 1107 |
| Last change recorded | 27 Dec 10:55:47 | 28 Dec 11:14:13 | 28 Dec 11:45:18 |

The first two results also had the same object GUID and password timestamp. The GUID identifies the directory object. The security identifier (SID) is the value Windows uses to identify the account in security decisions. Both comparisons mattered because I could have given a newly created user the same visible name.

I checked the move separately from the employee update. At 11:14:13 the account was under Finance, but `Department` was still empty and `Domain Users` was still the only group returned. Moving John had changed where I managed him. It had granted no Finance group membership.

On CLIENT01, `whoami` returned `lab\john` and `whoami /upn` returned `john@lab.test`. Windows loaded `C:\Users\john`, and `Test-Path` found `John-Domain-Logon-Test.txt` on the desktop.

I also compared the [SID displayed on the client](evidence/02-user-move/12-john-desktop.webp) with the full SID in the directory. Seeing the file in the existing profile gave me a practical check that a matching display name alone could never provide.

## 4. Why might a Finance report miss John?

I opened the General and Organization tabs. Moving John had left the job details blank. I entered his description, office, title, department and company and left Manager unset.

The employee update changed `whenChanged` to 11:45:18. John now appeared in my search for Finance staff with the title **Finance Assistant** and office **Dublin**. An employee report based on `Department` and an inventory based on OU location answer different questions.

I ran this query on DC01 from a normal file system prompt. The filter selects accounts by attribute. I requested the additional properties so I could display them alongside the name.

```powershell
Get-ADUser -Filter 'Department -eq "Finance"' -Properties Department,Title,Office |
    Format-Table Name,Department,Title,Office
```

[My output](evidence/03-attributes/16-department-query.png) contained one row, John. To check my understanding I worked through a **hypothetical** directory with two more employees. Ahmed is in Finance with an empty Department. Mohamed is in HR with Department set to Finance.

| Question in that example | Matching names |
|---|---|
| Who has Finance recorded as their department anywhere in the domain? | John and Mohamed |
| Who is under the Finance OU regardless of the attribute? | John and Ahmed |
| Who meets both conditions? | John |

The first two answers have the same count and different people. If HR reported a missing employee, I would ask for the names and the field used to generate the report before moving anyone. The [walkthrough](practical-walkthrough.md#6-update-employee-details-and-search-by-department) includes the alternative searches.

## 5. What would happen if John had to stop work for a week?

For a temporary absence I would disable the existing account and arrange an authorised review on the return date. Disabling preserves its identity and memberships. Deleting and recreating an account under the same name would give it a new SID. Neither operation automatically cleans up the local user profile on CLIENT01.

A contract with a known final day raises a different question. For example, if 31 January 2027 were the last permitted day, I would choose **Account expires → End of** that date and verify the intended cutoff in the relevant time zone. Expiration restricts new authentication and leaves the object in AD. Password ageing has its own setting. This was a planning example. [John's actual account](evidence/04-disable-enable/17-account-options.webp) showed **Never**.

I simulated the week-long absence in a single afternoon. With DC01 online, I disabled John while he was signed in to CLIENT01. He could still edit and save the desktop file. Once he signed out, Windows refused a fresh sign-in. I traced the refusal on CLIENT01 back to the administrative action on DC01.

I initially expected to find the same events on both computers. I found the clearest explanation by following the operation each computer performed.

| Time | Evidence | What I could establish |
|---|---|---|
| 12:05:42 | [4725 on DC01](evidence/04-disable-enable/21-event-4725.webp) | The administrator disabled John. |
| During the existing session | [PowerShell on CLIENT01](evidence/04-disable-enable/18-active-session.webp) | John could still read back his edit. His process retained its access token. |
| 12:20:27 | [4625 on CLIENT01](evidence/04-disable-enable/22-event-4625.webp) | The workstation rejected a new interactive logon. The substatus identified a disabled account. |
| 12:38:31 | [4722 on DC01](evidence/04-disable-enable/24-event-4722.webp) | The administrator enabled the same user. |
| Following sign-in | [Desktop file](evidence/04-disable-enable/25-restored-file.webp) | I could still read the line written in the earlier session. |

Lab 04 had shown that Windows could start a new session using cached information when the controller was unavailable. Here the controller could respond. Cached information did not override its refusal. Keeping an existing local session open was a third situation. If access must end immediately, I would also arrange authorised action on the endpoint and check active remote sessions.

## 6. Could an enabled user get a similar refusal?

John’s sign-in failed because I had disabled him. I wanted to see how I would recognise a policy lockout if a second user reported the same symptom. I used a disposable account, `LockoutTest`, so I could keep John’s settings and the domain default unchanged.

| Evidence on 28 December | John | LockoutTest |
|---|---|---|
| State when blocked | `Enabled=False`, `LockedOut=False` | `Enabled=True`, `LockedOut=True` |
| Cause recorded on DC01 | Administrator disabled the account, 4725 | Policy locked the account, 4740 |
| Useful clue | CLIENT01 logged 4625 with substatus `0xC0000072` | DC01 identified CLIENT01 as the caller |
| Recovery on DC01 | Enable account, 4722 | Unlock account, 4767 |

[Read both cases in chronological order](account-investigation.md)

Before creating the test policy, I had to interpret two values of zero. [The default policy](evidence/05-policy/26-default-policy.png) had no automatic lockout threshold. [John's own counter](evidence/05-policy/27-john-counter.webp) was zero at the time I checked it. I used Active Directory Administrative Center (ADAC) to create a fine-grained password policy called `PSO-Lockout-Lab`. I checked the [resultant policy](evidence/05-policy/32-effective-policy.png) for both accounts before continuing. Only LockoutTest returned that policy.

At 14:15:24 the counter was two. At 14:16:31 it reached three and the account locked. The gap was well inside the ten-minute reset interval. [Event 4740](evidence/06-lockout/35-event-4740.webp) named CLIENT01 as the caller and DC01 as the computer that recorded the event. That distinction gives me a starting point if an account keeps locking after each unlock.

I used **Unlock account**. [Event 4767](evidence/06-lockout/37-event-4767.webp) identified the administrator at 14:18:48, only two minutes and seventeen seconds later. The configured lockout duration was fifteen minutes. [The counter returned to zero](evidence/06-lockout/38-unlocked-state.png) while the last failure time remained visible. The [last sign-in capture](evidence/06-lockout/39-welcome.webp) shows **Welcome**. It does not show the desktop.

[My cleanup queries](evidence/06-lockout/40-cleanup.png) returned no remaining test user or fine-grained policy. The default threshold and both ten-minute intervals matched my starting values.

## 7. Would moving CLIENT01 affect its trust with the domain?

I recorded the computer account and tested the secure channel before the move. I created the remaining OUs at the domain root and moved CLIENT01 from `CN=Computers` to `OU=Workstations`. The computer retained its SID, GUID, DNS name and password timestamp. On CLIENT01, both `PartOfDomain` and `Test-ComputerSecureChannel` returned `True`.

**The two checks answered different questions.** The workstation reported membership in `lab.test`, and it could still use the secure channel. I had no reason to rejoin it.

| Check | Before | After |
|---|---|---|
| [Original path](evidence/07-computer-move/41-computer-before.webp) and [new path](evidence/07-computer-move/45-computer-after.webp) | `CN=CLIENT01,CN=Computers,DC=lab,DC=test` | `CN=CLIENT01,OU=Workstations,DC=lab,DC=test` |
| Last change | 27 Dec 09:34:32 | 28 Dec 14:43:14 |
| Machine password last set | 27 Dec 09:20:41 | 27 Dec 09:20:41 |
| Secure channel | [True](evidence/07-computer-move/42-channel-before.webp) | [True](evidence/07-computer-move/44-membership-and-channel.webp) |

I can now target the workstation independently of its user. A computer policy linked to Workstations could restrict USB storage on CLIENT01 even while John remains in Finance, subject to the policy's scope and filters. Moving that same object to Servers would only change its location and potentially its applicable policies and delegated permissions. Installing a server operating system is a separate task.

## Where I left the lab

| Location under `lab.test` | What I placed there |
|---|---|
| `Employees/Finance` | John |
| `Employees/HR` and `Employees/IT Support` | Department OUs. I removed the temporary test user from IT Support. |
| `Workstations` | CLIENT01 |
| `Servers` and `Groups` | Prepared for later exercises |
| `Domain Controllers` | DC01 remained here |

I left the default containers in place. I discussed GPO inheritance, delegation and resource access as design questions. I did not deploy a USB restriction, delegate administration or grant Finance share access in this lab. If John later reports that he cannot open a Finance share, I would check his group memberships and the permissions on the share and its files. His position in the directory alone cannot answer that question.


[Repeat the steps](practical-walkthrough.md) · [Review the account evidence](account-investigation.md) · [Test my understanding](quick-reference.md)
