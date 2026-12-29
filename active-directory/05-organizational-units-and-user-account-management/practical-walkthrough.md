# Organizing lab.test without losing a working sign-in

[Overview](README.md) · [Account investigation](account-investigation.md) · [Quick reference](quick-reference.md)

I started with DC01 online and CLIENT01 already joined to `lab.test`. My first check was where Active Directory had placed John and his workstation.

## Before changing the directory

I reused the two machines from [Domain Join](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/active-directory/04-domain-join). I kept the existing accounts so I could compare their identifiers, password timestamps and group memberships before and after each move.

| Where | What I needed |
|---|---|
| DC01, `192.168.100.11` | AD DS and DNS for `lab.test`, the ActiveDirectory PowerShell module and the two AD consoles. I used the lab administrator for changes. Read access is enough for the ordinary object queries. |
| CLIENT01, `192.168.100.21` | A joined Windows 11 Pro workstation using DC01 for DNS. I kept `CLIENT01\LocalAdmin` available for elevated local checks and used `LAB\john` for the file test. |
| John's desktop | The existing `John-Domain-Logon-Test.txt` from Lab 04. For a fresh reproduction, create a harmless text file with that name as John and check it before moving the user. |

In a delegated environment I would check rights to create and rename OUs, move objects from the source into the destination and manage the selected accounts. Editing a password policy requires its own authority. I kept the sign-in tests inside the isolated lab.

**Reading the commands.** I ran the AD queries in Windows PowerShell on DC01. The examples below use variables to reuse property lists and the original OU identity. The screenshots show the commands as I entered them. `-Properties` retrieves extra fields. `Format-List` and `Format-Table` only control presentation.

## 1. Inspect the default structure and create Employees

On DC01 I opened `dsa.msc` and selected **View → Advanced Features**. I clicked `lab.test` itself to see the object types in the right pane. I left the system containers alone. In Server Manager the equivalent route is **Tools → Active Directory Users and Computers**. Advanced Features exposes additional tabs such as Object and Attribute Editor. If the editor is missing, browse to the actual object in the tree and open its properties there.

I checked the parent before each creation. Choosing **New → Organizational Unit** at the domain root creates a top-level OU. Starting the same wizard on an existing OU creates a child. A folder icon alone tells me very little about the object's class.

<details>
<summary>Evidence 01 · The Type column distinguishes the default containers from Domain Controllers.</summary>

![Default structure](evidence/01-structure/01-default-structure.webp)

</details>

I right-clicked **lab.test → New → Organizational Unit**, entered `Employees` and checked that **Create in** showed the domain root. I kept **Protect container from accidental deletion** selected. That protection applies to the OU itself. Individual users inside it may still be deleted by an authorized operator.

<details>
<summary>Evidence 02 · I checked the parent and protection option before saving Employees.</summary>

![Create employees](evidence/01-structure/02-create-employees.webp)

</details>

I clicked **OK**, opened **Employees → Properties → Object** and compared the canonical name with the tree. In **Attribute Editor** I read the values without editing them.

<details>
<summary>Evidence 05 · Employees appears at the same level as the default containers.</summary>

![Employees tree](evidence/01-structure/05-employees-tree.webp)

</details>

<details>
<summary>Evidence 03 · The Object tab shows creation time, change sequence numbers and protection.</summary>

![Object properties](evidence/01-structure/03-object-properties.webp)

</details>

<details>
<summary>Evidence 04 · The class list and GUID describe the newly created OU.</summary>

![Attribute editor](evidence/01-structure/04-attribute-editor.webp)

</details>

| Observation | What I learned |
|---|---|
| `lab.test/Employees` | The canonical name reads from the domain down to the OU. |
| `top` and `organizationalUnit` | The schema defines a class hierarchy. The OU is a directory object in its own right. |
| `ou` and `name` both contained Employees | These attributes described this particular instance. An optional attribute showing `<not set>` had no value. |
| Original USN 24598 and current USN 24599 | These are local change sequence numbers on DC01. I would compare GUIDs to identify the same object across controllers. |
| GUID present | I could look the OU up again even after changing its name. An OU can have permissions controlling who manages it without being a security principal I can add to a file ACL. |

## 2. Rename the OU and find it again

I captured the original object before the rename. Keep the same PowerShell window open to reuse the values below.

```powershell
$oldDN = 'OU=Employees,DC=lab,DC=test'
$fields = 'whenCreated','whenChanged','ProtectedFromAccidentalDeletion'
$before = Get-ADOrganizationalUnit -Identity $oldDN -Properties $fields
$before | Format-List Name,DistinguishedName,ObjectGUID,whenCreated,whenChanged,ProtectedFromAccidentalDeletion
```

In ADUC I used **Employees → Rename**, entered `Staff` and pressed Enter. Then I searched using the saved GUID, the original DN and the new DN.

```powershell
Get-ADOrganizationalUnit -Identity $before.ObjectGUID -Properties $fields |
    Format-List Name,DistinguishedName,ObjectGUID,whenCreated,whenChanged,ProtectedFromAccidentalDeletion

# This lookup is expected to fail while the OU is named Staff.
Get-ADOrganizationalUnit -Identity $oldDN
Get-ADOrganizationalUnit -Identity 'OU=Staff,DC=lab,DC=test'
```

<details>
<summary>Evidence 07 · The second lookup uses the GUID from the first result and finds Staff.</summary>

![Rename by guid](evidence/01-structure/07-rename-by-guid.webp)

</details>

<details>
<summary>Evidence 06 · The old path fails while the Staff path returns the OU.</summary>

![Old and new dn](evidence/01-structure/06-old-and-new-dn.webp)

</details>

The failed lookup read `Get-ADOrganizationalUnit : Directory object not found`. I checked which identity I had supplied before treating it as a missing object. A GUID lookup returned Staff with the original creation time of 10:36:26. The change time advanced to 10:55:17. The new DN then resolved directly. The matching GUID confirmed that I had found the original OU. In ADUC I renamed Staff back to **Employees** before creating its children. Accidental deletion protection remained enabled.

## 3. Create the department OUs

I right-clicked **Employees** and repeated **New → Organizational Unit** for `Finance`, `HR` and `IT Support`. After each creation I returned to Employees so all three would be siblings. Selecting Employees showed all three together.

<details>
<summary>Evidence 08 · Finance, HR and IT Support share Employees as their immediate parent.</summary>

![Department ous](evidence/01-structure/08-department-ous.webp)

</details>

I read the Finance DN from the object back up the tree. `OU=Finance` is its relative distinguished name (RDN). The parent contributes `OU=Employees`, and `lab.test` contributes `DC=lab,DC=test`. A second Finance OU could exist under a different parent. Renaming Employees would change the DNs of its descendants too.

**What would an inherited policy reach?** Assuming normal inheritance and applicable filtering, a user setting linked to Employees could reach users in all three children. A link on Finance would not flow up to Employees or sideways to HR. I did not create any policy links here.

## 4. Capture John's identity and move him

I checked the existing user before opening the Move dialog. I wanted to compare group membership and password time as well as the object identifiers.

```powershell
$fields = 'Department','PasswordLastSet','whenCreated','whenChanged','PrimaryGroupID'
Get-ADUser -Identity john -Properties $fields |
    Format-List Name,SamAccountName,UserPrincipalName,DistinguishedName,ObjectGUID,SID,Enabled,Department,PasswordLastSet,PrimaryGroupID,whenCreated,whenChanged
Get-ADPrincipalGroupMembership -Identity john |
    Format-Table Name,GroupCategory,GroupScope
```

<details>
<summary>Evidence 09 · John starts in Users with a blank Department and one returned group.</summary>

![John before](evidence/02-user-move/09-john-before.webp)

</details>

On DC01 I opened **Users**, right-clicked **John → Move**, expanded **Employees**, selected **Finance** and clicked **OK**. I checked the destination and repeated the query block before changing any employee fields.

<details>
<summary>Evidence 11 · John appears directly inside Finance in ADUC.</summary>

![Finance members](evidence/02-user-move/11-finance-members.webp)

</details>

<details>
<summary>Evidence 10 · The Finance DN has changed while Department remains blank.</summary>

![John after](evidence/02-user-move/10-john-after.webp)

</details>

| Field | Before | After |
|---|---|---|
| DN | `CN=John,CN=Users,DC=lab,DC=test` | `CN=John,OU=Finance,OU=Employees,DC=lab,DC=test` |
| `whenChanged` | 27 Dec 10:55:47 | 28 Dec 11:14:13 |
| `Department` | Empty | Empty |
| Group returned | Domain Users, Global Security | Domain Users, Global Security |

The complete SID ending in `1107` matched. The GUID remained `c72839d1-56c7-4a5b-9d1f-7edf306223a5`. I also compared `PasswordLastSet` (27 Dec 10:55:47) and `whenCreated` (27 Dec 09:49:12). Both stayed the same.

I used `-Identity john` because the logon name would still work if the DN changed. The username and UPN stayed `john` and `john@lab.test`. The output from `Get-ADPrincipalGroupMembership` identified Domain Users as a global security group. The user's `PrimaryGroupID` of 513 agreed with that result. An OU move could change inherited administration over the object even when the group list stays the same.

## 5. Check John's desktop on CLIENT01

With DC01 online, I opened a standard PowerShell window in John’s session on CLIENT01. An elevated window opened with LocalAdmin's credentials would show the wrong identity for this check.

```powershell
whoami
whoami /upn
whoami /user
$env:USERPROFILE
$env:LOGONSERVER
$testFile = Join-Path ([Environment]::GetFolderPath('Desktop')) 'John-Domain-Logon-Test.txt'
Test-Path $testFile
```

<details>
<summary>Evidence 12 · John's process SID, profile path and desktop file match the original account.</summary>

![John desktop](evidence/02-user-move/12-john-desktop.webp)

</details>

I read the three identity commands together. The first gave the domain and account, the second the user principal name and the third the full SID. They described the same session. I matched the full SID with DC01, saw `C:\Users\john` and `\\DC01`, and found the existing file. This check concerned one workstation. Signing into a second computer with the same SID would not automatically copy local desktop files there.

The environment variables describe this process. In Lab 04 even a cached session displayed `\\DC01` as its logon server, so I would not use that value alone to prove current connectivity. `GetFolderPath` resolves the user's desktop and `Join-Path` appends the file name. `Test-Path` confirms existence. I checked the actual contents later.

## 6. Update employee details and search by department

Back on DC01, I opened **Employees → Finance → John → Properties**. I checked the empty fields on General and Organization before entering the values in the table.

<details>
<summary>Evidence 13 · Description and Office are empty before the employee update.</summary>

![General before](evidence/03-attributes/13-general-before.webp)

</details>

<details>
<summary>Evidence 14 · The Organization tab has no title, department, company or manager yet.</summary>

![Organization before](evidence/03-attributes/14-organization-before.webp)

</details>

| ADUC tab | Field | Value I entered | Directory attribute |
|---|---|---|---|
| General | Description | Finance Department Employee | `description` |
| General | Office | Dublin | `physicalDeliveryOfficeName` |
| Organization | Job Title | Finance Assistant | `title` |
| Organization | Department | Finance | `department` |
| Organization | Company | Lab Company | `company` |

I left Manager empty and selected **Apply → OK**. I checked the saved values and searched across the domain.

```powershell
$fields = 'DisplayName','Description','Office','Title','Department','Company','Manager','whenChanged'
Get-ADUser -Identity john -Properties $fields |
    Format-List Name,DisplayName,Description,Office,Title,Department,Company,Manager,DistinguishedName,SID,whenChanged

Get-ADUser -Filter 'Department -eq "Finance"' -Properties Department,Title,Office |
    Format-Table Name,Department,Title,Office
```

<details>
<summary>Evidence 15 · The employee attributes now have values while the Finance DN is unchanged.</summary>

![Employee details](evidence/03-attributes/15-employee-details.webp)

</details>

<details>
<summary>Evidence 16 · The domain-wide attribute query returned John in Dublin.</summary>

![Department query](evidence/03-attributes/16-department-query.png)

</details>

John appeared in the results. At 11:45:18 his DN was unchanged and his Department now matched the OU name. The earlier capture with an empty Department is what shows that these were independent changes.

**Why did I request Office explicitly?** The AD module exposes the office attribute as `Office`. A property can be used as a filter without appearing in the default displayed fields. I selected Title and Office as well to check that the correct employee appeared. The empty Manager field was intentional. Setting it would create a reporting relationship with another directory object.

### Optional comparison using the same domain

These are worked alternatives to the captured search. Run them on DC01 from a file system prompt. No extra sample users are needed.

```powershell
$base = 'OU=Finance,OU=Employees,DC=lab,DC=test'
Get-ADUser -Filter * -SearchBase $base -Properties Department |
    Format-Table Name,Department,DistinguishedName
Get-ADUser -Filter 'Department -eq "Finance"' -SearchBase $base -Properties Department |
    Format-Table Name,Department,DistinguishedName
```

The first query begins at Finance and accepts every user in that subtree. The second keeps the same starting point and adds an attribute condition. Add `-SearchScope OneLevel` to the Get-ADUser portion to exclude users in deeper OUs. I would compare names and paths, since two queries can return different users with the same total count.

## 7. Test a disabled account and a locked account

I kept John's session open. [Follow the account investigation](account-investigation.md) for the sign-in tests, the four account-management events, the failed interactive logon and cleanup. I finished that work before moving the workstation.

| Checkpoint | What to compare before continuing |
|---|---|
| [Disable and sign out](account-investigation.md#1-i-checked-johns-account-before-disabling-it) | Read the file while the session is open. Compare DC01 event 4725 with CLIENT01 event 4625 after sign-out. |
| [Restore John](account-investigation.md#4-i-enabled-john-and-checked-his-file) | Look for 4722, verify Enabled and read the original file as John. |
| [Check the policy](account-investigation.md#5-i-checked-whether-a-lockout-could-occur) | Compare the domain settings with the policy that applies to the disposable user. |
| [Lockout and recovery](account-investigation.md#7-i-compared-the-counter-with-the-lockout-event) | Match 4740 and 4767 to the same test account. Verify directory cleanup before returning here. |

## 8. Record CLIENT01 before the move

On DC01 I recorded the computer account. I used the same query before and after the move.

```powershell
$fields = 'OperatingSystem','PasswordLastSet','PrimaryGroupID','whenCreated','whenChanged'
Get-ADComputer -Identity CLIENT01 -Properties $fields |
    Format-List Name,SamAccountName,DNSHostName,DistinguishedName,ObjectGUID,SID,Enabled,OperatingSystem,PasswordLastSet,PrimaryGroupID,whenCreated,whenChanged
```

On **CLIENT01** I opened PowerShell as administrator and ran `Test-ComputerSecureChannel -Verbose`. It returned `True` before the move.

<details>
<summary>Evidence 41 · The original computer DN begins in the Computers container.</summary>

![Computer before](evidence/07-computer-move/41-computer-before.webp)

</details>

<details>
<summary>Evidence 42 · The workstation reports a healthy channel before the move.</summary>

![Channel before](evidence/07-computer-move/42-channel-before.webp)

</details>

I created **Workstations**, **Servers** and **Groups** directly under `lab.test` using **New → Organizational Unit**. I left DC01 in **Domain Controllers**.

<details>
<summary>Evidence 43 · The new OUs appear at the root beside Employees.</summary>

![Root ous](evidence/07-computer-move/43-root-ous.webp)

</details>

## 9. Move the computer and check both sides

In ADUC I opened **Computers → CLIENT01 → Move**, selected **Workstations** and confirmed. I selected the destination and repeated the query block on DC01.

<details>
<summary>Evidence 46 · ADUC shows CLIENT01 inside Workstations.</summary>

![Workstations](evidence/07-computer-move/46-workstations.webp)

</details>

<details>
<summary>Evidence 45 · The new DN contains Workstations and the computer retains its GUID and SID.</summary>

![Computer after](evidence/07-computer-move/45-computer-after.webp)

</details>

| Attribute | Original value | Value after the move |
|---|---|---|
| DistinguishedName | `CN=CLIENT01,CN=Computers,DC=lab,DC=test` | `CN=CLIENT01,OU=Workstations,DC=lab,DC=test` |
| whenChanged | 27 Dec 09:34:32 | 28 Dec 14:43:14 |
| ObjectGUID | `2486c129-3f23-469c-949e-b9f9836dfefa` | Same |
| Computer SID | `S-1-5-21-3736860243-236401197-398187521-1106` | Same |
| PasswordLastSet and whenCreated | 27 Dec 09:20:41 | Same |
| PrimaryGroupID | 515 | 515 |
| DNSHostName | `CLIENT01.lab.test` | Same |

On **CLIENT01** I checked both membership and the working connection to the domain.

```powershell
Get-CimInstance Win32_ComputerSystem | Select-Object Name,Domain,PartOfDomain
Test-ComputerSecureChannel -Verbose
```

<details>
<summary>Evidence 44 · Membership and secure channel both return True after the move.</summary>

![Membership and channel](evidence/07-computer-move/44-membership-and-channel.webp)

</details>

I saw `CLIENT01`, `lab.test` and `True`. The secure channel check also returned `True`. The computer still ran Windows 11 Pro. The new location gives me a place to link workstation settings in a later exercise.

The CIM query reads the workstation's membership configuration. The second command tests its secure channel with the domain and `-Verbose` explains the Boolean result. The timestamp on DC01 showed when the password was last set. The test on CLIENT01 checked whether the channel worked at that moment. I ran it without `-Repair`.

## What I kept

I retained Employees with its three departments, John under Finance, and CLIENT01 under Workstations. I kept the Servers and Groups OUs available for later work. Neither required moving the controller. I did not redirect the default location for future joins. The temporary policy and account were gone from the directory.

[Review the findings](README.md) · [Try the revision questions](quick-reference.md)
