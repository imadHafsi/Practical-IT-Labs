# 06. Security Groups and Group Scopes

In [Lab 05](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/active-directory/05-organizational-units-and-user-account-management), I moved John's account into the Finance organisational unit (OU).

**Would moving John into the Finance OU also give him access to a shared Finance folder?**

No. The OU tells me where to find John's account in Active Directory. To give him access to a folder, I need to set permissions on that folder.

I could give John permission directly. But what happens when another employee joins Finance? I would have to open the folder permissions again and add the new employee.

Instead, I can give a **security group** permission to use the folder. When a new employee joins Finance, I can add their account to the group.

That was my starting point for this lab. I wanted to see how John becomes a member of a group and how I can check that Windows recognises his membership.

> **Lab boundary.** I set up and tested the groups in `lab.test`. I will create the shared folder on `FS01` and test file access in Lab 07.

[Follow the steps on DC01 and CLIENT01](practical-walkthrough.md) · [Review the questions](quick-reference.md)

## 1. Which groups did John already belong to?

I started on `DC01`, the domain controller. I signed in as `LAB\Administrator` and opened **Server Manager → Tools → Active Directory Users and Computers**.

Under **lab.test → Users**, I found [several groups that already existed](evidence/01-default-groups/01-default-groups.webp). One of them was `Domain Users`. I had never added John to it myself, so I checked his account.

I opened **Employees → Finance → John → Properties → Member Of**.

[John's properties](evidence/01-default-groups/02-john-primary.webp) showed one group, `Domain Users`. At the bottom of the window, **Primary group** also showed `Domain Users`.

I opened [Administrator's properties](evidence/01-default-groups/03-administrator-primary.webp) to compare the two accounts. Administrator belonged to six groups, including Domain Admins, but had the same primary group as John. That helped me understand why the word *primary* tells me very little about what a user is allowed to do.

### Why did PowerShell show an empty list?

I ran this command on DC01 to check the same account.

```powershell
Get-ADUser -Identity john -Properties MemberOf,PrimaryGroupID |
    Format-List Name,PrimaryGroupID,MemberOf
```

The result looked surprising at first.

```text
Name           : John
PrimaryGroupID : 513
MemberOf       : {}
```

I expected to see Domain Users in `MemberOf`. Active Directory records the primary group separately. The **Member Of** tab brings both pieces of information together. In PowerShell I had to read both fields.

I looked up [Domain Users on DC01](evidence/01-default-groups/04-user-comparison.webp). Its security identifier (SID) ended in `513`. That final number is called the relative identifier (RID). It matched John's `PrimaryGroupID`.

John's own SID ended in `1107`. One number identified John. The other identified his primary group.

### Do computers also belong to groups?

I checked the same fields for the two computers. The [PowerShell results](evidence/01-default-groups/07-computer-comparison.webp) gave me a useful comparison.

| Account | Primary group | PrimaryGroupID |
|---|---|---:|
| John | Domain Users | 513 |
| Administrator | Domain Users | 513 |
| CLIENT01 | Domain Computers | 515 |
| DC01 | Domain Controllers | 516 |

In [CLIENT01's properties](evidence/01-default-groups/05-client-primary.webp), I noticed `lab.test/Users` beside Domain Computers. I had moved CLIENT01 into Workstations in Lab 05. Why did the window still say Users? The column showed where **the group** was stored. The computer account was still in Workstations.

I saw a similar distinction on [DC01](evidence/01-default-groups/06-dc-primary.webp). I found the computer account inside the Domain Controllers OU and a security group called Domain Controllers inside Users. Two objects can share a name and serve different purposes.

## 2. Which options should I choose for a Finance group?

I returned to the **Groups** OU I had created in Lab 05. I right-clicked it and selected **New → Group**.

The [creation window](evidence/02-group-creation/08-new-group.webp) asked me to make two choices.

### Group type — What will I use the group for?

I chose **Security** because I wanted to use the group to manage access to files.

The other option was **Distribution**. I would consider that for an email list such as Finance announcements. I would also need a compatible mail system to deliver the messages. We had no mail server in this lab.

### Group scope — Who can join, and where can I use the group?

John belongs to `lab.test`. I wanted to group Finance employees who have accounts in that same domain. I chose **Global**.

At first I thought *Global* meant I could add a user from any domain. To understand the rule, I imagined two domains in one forest.

Suppose John has an account in Ireland and Mohamed has one in France. I create a **Global** group in Ireland. John can join it directly. Mohamed cannot. I can still grant that Irish group permission to use a folder on a French server.

Now suppose the folder is in Ireland and both employees need access. A **Domain Local** group in Ireland can accept **both** John and Mohamed. The word *local* limits where I can grant permissions to the group.

| Scope of a group created in Ireland | Can John from Ireland join? | Can Mohamed from France join? | Where can I grant it permissions in this example? |
|---|---|---|---|
| Global | Yes | No | Ireland and France |
| Domain Local | Yes | Yes | Ireland only |
| Universal | Yes | Yes | Ireland and France |

A **Universal** group can bring together Global groups from several domains in the same forest. I only had one domain, so I kept the implementation to Global and Domain Local groups. I kept the [rules for putting groups inside other groups](quick-reference.md#group-scope-rules) for revision.

## 3. What happened when I created GG-Finance?

I entered `GG-Finance` and kept **Global** and **Security** selected. I used `GG` as a reminder that I had chosen Global. The settings in the dialog determine how the group works.

I saved the group, added a [description](evidence/02-group-creation/09-finance-general.webp) and opened **Members**. The [list was empty](evidence/02-group-creation/10-empty-members.webp). John already worked in Finance, but I still had to add him.

Before I did, I [recorded the group's properties](evidence/02-group-creation/11-empty-group-query.png). The empty group already had its own SID ending in `1109` and a unique object identifier (ObjectGUID). That gave me a way to check whether I was looking at the same group after making a change.

## 4. How could I verify that I added the right John?

In **GG-Finance → Properties → Members**, I selected **Add**, entered `john` and clicked **Check Names**. I confirmed the account and saved the change.

I checked the result from both directions.

| Window | What I saw |
|---|---|
| [GG-Finance → Members](evidence/03-direct-membership/12-john-as-member.webp) | John, with his existing location under Employees/Finance |
| [John → Member Of](evidence/03-direct-membership/13-john-two-groups.webp) | Domain Users and GG-Finance |

I remember these two tabs by asking **Who is in this group?** for Members and **Which groups do I belong to?** for Member Of.

The [PowerShell results](evidence/03-direct-membership/14-direct-membership.webp) let me compare the values before and after the change.

| Property | Before | After |
|---|---|---|
| Members of GG-Finance | Empty | John |
| John's `MemberOf` | Empty | GG-Finance |
| John's primary group ID | 513 | 513 |
| John's SID ending | 1107 | 1107 |
| Group SID ending | 1109 | 1109 |
| Group creation time | 12:14:05 | 12:14:05 |
| Last change recorded on the group | 12:14:30 | 12:26:04 |

The group GUID also stayed the same. I had edited the description before the first reading. Later, the Security log helped me identify exactly what changed at 12:26:04.

## 5. Why did I create a second group for Finance?

So far I had only answered one question. **Who works in Finance?** John was my first member.

Now I wanted to plan two levels of access to the same folder. Finance staff should be able to edit files. HR staff should be able to read them.

I used Global groups for the departments and Domain Local groups for the two levels of access. I [checked the five groups together](evidence/03-direct-membership/16-groups-ou.webp) before adding one group to another.

| Group | What the name means in my lab |
|---|---|
| `GG-Finance` | People in Finance |
| `GG-HR` | People in Human Resources |
| `GG-IT-Support` | People in IT Support |
| `DL-Finance-Modify` | The group I plan to give Modify permission on the Finance folder |
| `DL-Finance-Read` | The group I plan to give Read permission on the same folder |

The name `DL-Finance-Read` was easy to misread. **Finance refers to the folder.** The people who needed Read access were in HR.

## 6. How did John become a member of a second group?

I opened **DL-Finance-Modify → Members** and added `GG-Finance`. Adding one group to another is called **group nesting**.

John now belonged to `GG-Finance` directly and to `DL-Finance-Modify` indirectly through that first group.

I used the other tab for HR. I opened **GG-HR → Member Of** and added `DL-Finance-Read`. I left IT Support outside both groups.

### Why did two searches return different names?

On DC01 I ran the same query twice, adding one option the second time.

```powershell
Get-ADGroupMember -Identity "DL-Finance-Modify"
Get-ADGroupMember -Identity "DL-Finance-Modify" -Recursive
```

The [first result](evidence/04-nesting/17-direct-and-recursive.png) showed `GG-Finance`. That was the object I had added directly. I expected the second result to list both the group and John. It returned **John alone**. The recursive search followed the group to the user inside it.

To explain how John got there, I [checked GG-Finance](evidence/04-nesting/18-nested-links.png). Its Members field contained John and its MemberOf field contained DL-Finance-Modify. John's own `MemberOf` still showed only GG-Finance.

### Where does AGDLP fit?

By this point I had worked through the first three parts of a common approach to managing permissions.

| Part | Meaning | My example |
|---|---|---|
| A | Account | John |
| G | Global group | GG-Finance |
| DL | Domain Local group | DL-Finance-Modify |
| P | Permission | Modify on the Finance folder, planned for Lab 07 |

If another employee joins Finance, I can add that account to GG-Finance. The existing group relationship takes care of the next step.

## 7. Did John's workstation see the change?

I switched to `CLIENT01`. John was already signed in. I opened PowerShell in his session and ran `whoami /groups`. Neither Finance group appeared.

I signed out and signed back in. This time **both groups appeared**, including the one missing from John's `MemberOf` field on DC01.

Windows creates an **access token** when a user signs in. It contains the user's identity and the security groups Windows can use when checking access. I wanted to see what would happen if I removed John's membership while he kept working.

I left his desktop open, returned to DC01 and removed John from GG-Finance. Then I compared the two computers again.

| When I checked | On DC01 | In John's session on CLIENT01 |
|---|---|---|
| After adding John, before signing out | John was a member | Neither Finance group appeared |
| After a fresh sign-in | John was a member | Both appeared |
| Immediately after removing John | John was no longer a member | Both still appeared |
| After `gpupdate /force` | John was still removed | Both still appeared |
| After signing out and back in | John was still removed | Neither appeared |

[Both policy updates succeeded](evidence/05-access-tokens/22-policy-refresh.webp). They left the group list in that session unchanged. The [next sign-in](evidence/05-access-tokens/23-new-session-after-removal.webp) reflected the removal. John's own SID stayed the same.

This gave me a practical question to ask on a support call. **Was the user already signed in when the group membership changed?** I would check that before repeating the change or resetting a password.

[Follow the experiment on both computers](membership-and-access-tokens.md)

## 8. How did I verify that John was back in Finance?

I restored John to GG-Finance through his **Member Of** tab. On DC01, I opened **Event Viewer → Windows Logs → Security**. I found two events with the same ID, the same user and the same group. The times told me which one confirmed the restoration.

| Time on 30 December 2026 | Event | What happened |
|---|---|---|
| 12:26:04 | [4728](evidence/06-audit-and-restoration/26-event-4728-first.webp) | I added John for the first time |
| 13:48:52 | [4729](evidence/06-audit-and-restoration/29-event-4729.webp) | I removed him during the experiment |
| 13:59:12 | [4728](evidence/06-audit-and-restoration/30-event-4728-restored.webp) | I added him back |

I repeated the [recursive lookup](evidence/06-audit-and-restoration/31-restored-recursive.png). John appeared again with his original SID. The event showed when I restored the direct membership. The query showed that the indirect membership worked again.

I kept the five groups for Lab 07. My last workstation capture was taken before I restored John. When I start the file server lab, I will sign John in again, check his groups and test what he can actually open and change on `\\FS01\Finance`.

[Practical walkthrough](practical-walkthrough.md) · [All six audit records](membership-and-access-tokens.md#7-reconstruct-the-sequence-on-dc01) · [Revision questions](quick-reference.md)
