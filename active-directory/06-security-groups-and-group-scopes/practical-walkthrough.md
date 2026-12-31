# Lab 06 walkthrough · Add John to a security group and check his session

[Lab overview](README.md) · [Session and audit evidence](membership-and-access-tokens.md) · [Revision guide](quick-reference.md)

I started with John in the Finance OU and no Finance groups. My first task was to find out which groups he already belonged to. By the end I could explain why a group appeared on DC01 before John could see it on his desktop.

## Prepare the two computers

| Computer | Account | What I used it for |
|---|---|---|
| DC01 · `192.168.100.11` | `LAB\Administrator` | Manage groups, run the Active Directory PowerShell commands and read the Security log |
| CLIENT01 · `192.168.100.21` | `LAB\john` | Check the groups Windows recognised in John's session |

Both computers were on my isolated lab network. CLIENT01 used DC01 for DNS. I continued from [Lab 05](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/active-directory/05-organizational-units-and-user-account-management). I needed no file server for this exercise.

> **Before adding John in step 6**, make sure he is already signed in to CLIENT01 with DC01 online. Leave his desktop open. This gives you an older session to compare with a new one later. If you have already added him, the removal test in step 10 still demonstrates the difference.

## Stage 1. Find the groups that already exist

### 1. Open Active Directory Users and Computers on DC01

1. I opened **Server Manager → Tools → Active Directory Users and Computers** (ADUC).
2. I expanded **lab.test** and selected **Users**. I could see user accounts and groups in the same list.
3. I read the **Type** column beside Domain Users. The entry showed **Security Group – Global**. I kept this window open for the next step.

<details>
<summary>Evidence 01 · The Type column distinguishes Global, Domain Local and Universal groups inside Users.</summary>

![Default groups](evidence/01-default-groups/01-default-groups.webp)

</details>

| Group I found | Why I checked it |
|---|---|
| Domain Users and Domain Computers | Default primary groups for an ordinary domain user and member workstation |
| Domain Controllers | The Global group shares a name with the OU holding DC01 |
| Domain Admins, Enterprise Admins and Schema Admins | Different administrative responsibilities visible on Administrator |
| DnsAdmins and Group Policy Creator Owners | Examples of groups associated with specific administrative tasks |

### 2. Compare John with Administrator

I opened **Employees → Finance → John → Properties → Member Of**, recorded the list and read **Primary group** at the bottom. I repeated this under **Users → Administrator**. I did not use **Set Primary Group**.

<details>
<summary>Evidence 02 · John had Domain Users as his primary group after the OU move.</summary>

![John primary](evidence/01-default-groups/02-john-primary.webp)

</details>

<details>
<summary>Evidence 03 · Administrator had six displayed entries and the same primary group as John.</summary>

![Administrator primary](evidence/01-default-groups/03-administrator-primary.webp)

</details>

**On DC01**, I opened Windows PowerShell. I used the Active Directory module to read the same information one field at a time. The commands in steps 2–9 only read the directory.

I started with John. `-Identity` tells PowerShell which account to look up. `-Properties` asks for additional fields. The pipe (`|`) passes the result to `Format-List` so I can read each field on its own line.

```powershell
Get-ADUser -Identity john -Properties MemberOf,PrimaryGroupID |
    Format-List Name,SID,PrimaryGroupID,MemberOf

```

I then checked Administrator and looked up Domain Users to see which number identified that group.

```powershell
Get-ADUser -Identity Administrator -Properties MemberOf,PrimaryGroupID |
    Format-List Name,SID,PrimaryGroupID,MemberOf

Get-ADGroup -Identity "Domain Users" |
    Format-List Name,SID,GroupCategory,GroupScope
```

<details>
<summary>Evidence 04 · Both accounts show 513. The Domain Users SID ends in 513 and the group is Global and Security.</summary>

![User comparison](evidence/01-default-groups/04-user-comparison.webp)

</details>

John had an empty `MemberOf`. I compared `PrimaryGroupID` with the last number in the group SID. Both were 513. That explains why the GUI could show Domain Users even when the direct list was empty. Administrator's output ended with an ellipsis. From the six GUI entries I expected five additional direct memberships. I could not count all five from the abbreviated text alone.

**Optional check for a truncated list.** These expressions expand the values and count them. They do not add the primary group or enumerate nested paths.

```powershell
(```

I then checked Administrator and looked up Domain Users to see which number identified that group.

```powershell
Get-ADUser -Identity Administrator -Properties MemberOf).MemberOf
(```

I then checked Administrator and looked up Domain Users to see which number identified that group.

```powershell
Get-ADUser -Identity Administrator -Properties MemberOf).MemberOf.Count
```

### 3. Check CLIENT01 and DC01 in the same console

I opened **Workstations → CLIENT01 → Properties → Member Of**, then **Domain Controllers → DC01 → Properties → Member Of**. The folder column points to the listed group. Seeing `lab.test/Users` there was consistent with the workstation itself being in Workstations.

<details>
<summary>Evidence 05 · CLIENT01 shows Domain Computers under Users.</summary>

![Client primary](evidence/01-default-groups/05-client-primary.webp)

</details>

<details>
<summary>Evidence 06 · DC01 shows Domain Controllers as its primary group.</summary>

![Dc primary](evidence/01-default-groups/06-dc-primary.webp)

</details>

```powershell
Get-ADComputer -Identity CLIENT01 -Properties MemberOf,PrimaryGroupID |
    Format-List Name,SID,PrimaryGroupID,MemberOf

Get-ADComputer -Identity DC01 -Properties MemberOf,PrimaryGroupID |
    Format-List Name,SID,PrimaryGroupID,MemberOf
```

<details>
<summary>Evidence 07 · The account RIDs are 1106 and 1003. The primary group RIDs are 515 and 516.</summary>

![Computer comparison](evidence/01-default-groups/07-computer-comparison.webp)

</details>

`Get-ADComputer` selects computer objects. The two empty membership lists made sense once I looked at the separate primary group field. I left both computer accounts unchanged.

## Stage 2. Create and inspect the first group

### 4. Create GG-Finance in the Groups OU

I right-clicked **lab.test → Groups → New → Group**. I checked **Create in** before typing a name. The existing Groups OU was my administrative location for all five groups.

<details>
<summary>Evidence 08 · The dialog opened in lab.test/Groups with Global and Security selected.</summary>

![New group](evidence/02-group-creation/08-new-group.webp)

</details>

| Field | What I chose | Why |
|---|---|---|
| Group name | `GG-Finance` | GG is my abbreviation for Global group. |
| Group name (pre-Windows 2000) | `GG-Finance` | I kept the automatically filled account name, also called `sAMAccountName`. |
| Group scope | Global | I wanted to add accounts from our own domain. |
| Group type | Security | I wanted to use this group to manage access. |

I clicked **OK**, then reopened **GG-Finance → Properties → General**. I entered the following description.

```text
Global security group for Finance department employees.
```

I clicked **Apply** and opened **Members**. I expected to see an empty list even though John was already in the Finance OU.

<details>
<summary>Evidence 09 · The General tab shows the scope, type and description. Domain local is unavailable as a direct conversion from Global.</summary>

![Finance general](evidence/02-group-creation/09-finance-general.webp)

</details>

<details>
<summary>Evidence 10 · The empty list establishes the starting state before I selected John.</summary>

![Empty members](evidence/02-group-creation/10-empty-members.webp)

</details>

I used Members to see who belonged to the group, Member Of to see where the group belonged and General for its settings. Managed By can record a manager. I did not delegate membership administration here.

### 5. Record the empty group

I wanted to compare the same group before and after adding John. I ran both commands on DC01 and kept the output. The first finds the group. The second lists the people or groups directly inside it.

```powershell
Get-ADGroup -Identity "GG-Finance" `
    -Properties Members,MemberOf,Description,WhenCreated,WhenChanged |
    Format-List Name,SamAccountName,DistinguishedName,
    ObjectClass,ObjectGUID,SID,GroupCategory,GroupScope,
    Description,Members,MemberOf,WhenCreated,WhenChanged

Get-ADGroupMember -Identity "GG-Finance"
```

<details>
<summary>Evidence 11 · The group already had a GUID and RID 1109. The second command returned to the prompt without listing a member.</summary>

![Empty group query](evidence/02-group-creation/11-empty-group-query.png)

</details>

The successful lookup by name helped me interpret the empty result. I recorded `CN=GG-Finance,OU=Groups,DC=lab,DC=test`, `WhenCreated` at 12:14:05 and `WhenChanged` at 12:14:30. When copying multiline commands, keep the backtick as the last character on its line.

### 6. Add John and check both tabs

**Pause before clicking Add.** For the later comparison, John needs an existing desktop session on CLIENT01. Leave that session open and make the change on DC01.

1. I opened **GG-Finance → Properties → Members → Add**.
2. I entered `john`, used **Check Names** and checked that Windows resolved the intended domain account.
3. I selected **OK → Apply** and reviewed the list.
4. I closed the group and reopened **Employees → Finance → John → Properties → Member Of**.

<details>
<summary>Evidence 12 · The group lists John and points to his existing Finance OU.</summary>

![John as member](evidence/03-direct-membership/12-john-as-member.webp)

</details>

<details>
<summary>Evidence 13 · John now shows two entries. Domain Users remains primary and GG-Finance resides in Groups.</summary>

![John two groups](evidence/03-direct-membership/13-john-two-groups.webp)

</details>

I repeated the group lookup, asked for direct members and checked the account from the opposite direction.

```powershell
Get-ADGroup -Identity "GG-Finance" `
    -Properties Members,MemberOf,WhenCreated,WhenChanged |
    Format-List Name,DistinguishedName,ObjectGUID,SID,
    Members,MemberOf,WhenCreated,WhenChanged

Get-ADGroupMember -Identity "GG-Finance"

Get-ADUser -Identity john -Properties MemberOf,PrimaryGroupID |
    Format-List Name,DistinguishedName,SID,PrimaryGroupID,MemberOf
```

<details>
<summary>Evidence 14 · The group changed at 12:26:04. The direct member is John, RID 1107, and his primary group ID is still 513.</summary>

![Direct membership](evidence/03-direct-membership/14-direct-membership.webp)

</details>

John's DN remained `CN=John,OU=Finance,OU=Employees,DC=lab,DC=test`. The group's own `MemberOf` was still empty. I had added a person to a group without putting that group into another one.

## Stage 3. Prepare Read and Modify groups for one folder

I planned to give Finance staff Modify access and HR staff Read access to the same Finance folder. I used `GG` for the department groups and `DL` for the Domain Local groups that will receive permissions in Lab 07.

### 7. Create the remaining groups

I repeated **Groups → New → Group** for each row, used the matching pre-Windows 2000 name and kept **Security**. For the last two I explicitly changed the default Global selection to **Domain local** before clicking OK. I set each description under **Properties → General**.

| Name | Scope | Description |
|---|---|---|
| GG-HR | Global | Global security group for Human Resources department employees. |
| GG-IT-Support | Global | Global security group for IT Support department employees. |
| DL-Finance-Read | Domain local | Domain local security group intended to grant read access to the Finance shared folder. |
| DL-Finance-Modify | Domain local | Domain local security group intended to grant modify access to the Finance shared folder. |

```powershell
Get-ADGroup -Filter * `
    -SearchBase "OU=Groups,DC=lab,DC=test" |
    Sort-Object Name |
    Format-Table Name,GroupCategory,GroupScope,SID -AutoSize
```

I limited the search to the Groups subtree. The wildcard matched all groups there. Sorting made it easy to compare the two DL entries and three GG entries against their actual scopes.

<details>
<summary>Evidence 15 · The five SIDs share the domain prefix and end in distinct RIDs from 1109 to 1113.</summary>

![Group inventory](evidence/03-direct-membership/15-group-inventory.png)

</details>

<details>
<summary>Evidence 16 · The descriptions in ADUC distinguish the department groups from the two planned levels of Finance access.</summary>

![Groups ou](evidence/03-direct-membership/16-groups-ou.webp)

</details>

### 8. Add one group to another

I started with Finance. I wanted every member of GG-Finance to belong to DL-Finance-Modify. I opened the group that would receive the new member. For HR, I opened the department group first and used its **Member Of** tab instead.

I used two different tabs to practise the same operation. In each dialog I clicked **Check Names → OK → Apply → OK**.

| Object I opened | Path in Properties | Name I added |
|---|---|---|
| DL-Finance-Modify | Members → Add | `GG-Finance` |
| GG-HR | Member Of → Add | `DL-Finance-Read` |

The destination in both cases was a Domain Local group. A Global group cannot contain a Domain Local group. I kept John out of the outer group's direct list and left GG-IT-Support outside both paths.

### 9. Compare the direct and recursive queries

```powershell
Get-ADGroupMember -Identity "DL-Finance-Modify"
Get-ADGroupMember -Identity "DL-Finance-Modify" -Recursive
```

<details>
<summary>Evidence 17 · The same destination returned GG-Finance as a group first and John as a user with the recursive switch.</summary>

![Direct and recursive](evidence/04-nesting/17-direct-and-recursive.png)

</details>

I read the `objectClass` and SID suffix as well as the name. The direct query returned `group` and 1109. The recursive query followed that group to `user` and 1107. To reconstruct the route, I needed the intermediate links.

```powershell
Get-ADUser -Identity john -Properties MemberOf,PrimaryGroupID |
    Format-List Name,PrimaryGroupID,MemberOf

Get-ADGroup -Identity "GG-Finance" -Properties Members,MemberOf |
    Format-List Name,Members,MemberOf

Get-ADGroupMember -Identity "DL-Finance-Read"
```

<details>
<summary>Evidence 18 · John points to GG-Finance. That group points to DL-Finance-Modify. The Read group contains GG-HR.</summary>

![Nested links](evidence/04-nesting/18-nested-links.png)

</details>

This was the last checkpoint before changing anything in John's session. If the recursive result is empty at this stage, inspect the direct members of each group in turn. An empty role group can still be nested correctly.

## Stage 4. Compare sessions and restore membership

### 10. Compare the old session with a new one

I switched computers several times here. I kept the two windows separate so I could tell which machine produced each result. The [full comparison with screenshots](membership-and-access-tokens.md) follows this same sequence.

1. **CLIENT01, John.** In his existing desktop session I opened ordinary PowerShell and ran the three commands below. Neither Finance group appeared.

   ```powershell
   whoami
   whoami /user
   whoami /groups
   ```

2. **CLIENT01, John.** I saved my work, signed out and signed back in. I repeated the commands. Both `GG-Finance` and `DL-Finance-Modify` appeared. I kept this session open.
3. **DC01, Administrator.** In ADUC I opened **Groups → GG-Finance → Properties → Members**. I selected John, clicked **Remove → Yes → Apply → OK** and left the group itself in place. I checked the direct list and the nested group again.

   ```powershell
   Get-ADUser john -Properties MemberOf,PrimaryGroupID |
       Format-List Name,MemberOf,PrimaryGroupID
   Get-ADGroupMember DL-Finance-Modify -Recursive
   ```

   John's direct list was empty, 513 remained and the recursive search no longer returned John.

4. **CLIENT01, same session.** I ran these commands in order. The first and last results both showed the two Finance groups, even though Windows reported that both policy updates succeeded.

   ```powershell
   whoami /groups
   gpupdate /force
   whoami /groups
   ```

5. **CLIENT01, John.** I signed out and back in again. I repeated the three identity checks from the first step. Neither Finance group appeared. I recorded this result before restoring membership.
6. **DC01, Administrator.** I opened **Employees → Finance → John → Properties → Member Of → Add**. I entered `GG-Finance` and selected **Check Names → OK → Apply → OK**. This restored the original direct membership.
7. **DC01, Administrator.** I opened **Event Viewer → Windows Logs → Security → Filter Current Log**. In the Event IDs field I entered `4727,4728,4729,4731,4732`. I checked the **General** tab of each relevant event. I found the later addition of John at 13:59:12, after the 13:48:52 removal. [See the six event details](membership-and-access-tokens.md#7-reconstruct-the-sequence-on-dc01).
8. **DC01, Administrator.** I reran `Get-ADGroupMember DL-Finance-Modify -Recursive`. John appeared again. That was my final directory check.

### 11. What I kept for Lab 07

| Check | Last recorded state |
|---|---|
| John | Same account in Employees/Finance, restored to GG-Finance |
| Finance | GG-Finance nested in DL-Finance-Modify. John returned by the final recursive query. |
| HR | GG-HR nested in DL-Finance-Read. No HR user access test. |
| IT Support | No assignment to either Finance group in this exercise |
| CLIENT01 | Last token capture taken after removal and before restoration |
| File permissions | No share or NTFS changes in this exercise |

I retained all five groups. Before using John in the next lab I would start a fresh domain session with DC01 available and check the two Finance SIDs again.

[Review the findings](README.md) · [Practise the questions](quick-reference.md)
