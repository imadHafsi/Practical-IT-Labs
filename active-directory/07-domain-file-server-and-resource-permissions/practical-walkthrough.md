# Building FS01 and testing the Finance share

[Lab overview](README.md) · [Permissions investigation](permissions-and-inheritance.md) · [Quick reference](quick-reference.md)

I started with a working domain and ended with a department transfer. My success criteria were simple. Finance could work with files, HR could read them and ordinary IT Support staff could not open the share. When John moved into the HR role, I wanted the server to enforce the new access without changing its permissions.

I use the GUI paths below to make the setup repeatable. Where a screenshot shows only the result, the steps describe how to reproduce that state. I use PowerShell where it makes the identity, configuration or exact failure easier to see.

## 1. Prepare an independent server

**On the VMware host.** I needed DC01 running for DNS and the domain join. CLIENT01 could wait until the employee tests. My existing SERVER1 and the reusable WS-Template could stay powered off.

<details>
<summary>My VMware inventory before I created FS01. DC01 was running and CLIENT01 was suspended.</summary>

![My VMware inventory before I created FS01. DC01 was running and CLIENT01 was suspended.](evidence/01-server-preparation/01-vmware-library.webp)

</details>

1. Select the powered-off `WS-Template` prepared with Sysprep and open **Manage > Clone**.
2. Select the current generalised state as the source. Choose **Create a full clone** and name the new VM `FS01`.
3. Save it in its own folder. Check the VM settings before starting it.

| Setting | My lab value |
| --- | --- |
| Memory | 2 GB |
| Virtual processors | 2 |
| System disk | 80 GB NVMe |
| Network adapter | Custom, VMnet1 |

<details>
<summary>The new FS01 VM had one system disk. Its adapter was assigned to VMnet1.</summary>

![The new FS01 VM had one system disk. Its adapter was assigned to VMnet1.](evidence/01-server-preparation/02-full-clone.webp)

</details>

A full clone makes the virtual disk independent of its parent. I relied on the prior Windows generalisation for the new machine identity. These resource values describe my small lab VM.

4. Power on the clone. Complete the Windows first-start prompts, choose the regional and keyboard settings, accept the licence terms and set a local Administrator password.
5. Sign in as the local Administrator and open Windows PowerShell as administrator.

```powershell
hostname
whoami
Get-CimInstance Win32_ComputerSystem |
    Select-Object Name, Domain, PartOfDomain
Get-NetIPConfiguration
Get-LocalUser -Name Administrator |
    Select-Object Name, Enabled, SID
```

I used the first two commands to distinguish the Windows name from the VMware display name and identify the current account. The computer system query established domain membership. The last two commands gave me the network starting point and the identity I would compare after joining.

<details>
<summary>Windows had generated its own name. I found WORKGROUP, PartOfDomain False and Ethernet0 disconnected.</summary>

![Windows had generated its own name. I found WORKGROUP, PartOfDomain False and Ethernet0 disconnected.](evidence/01-server-preparation/03-initial-identity.png)

</details>

The enabled Administrator account had SID `S-1-5-21-1932877075-3945989706-664607344-500`. The final `500` is the relative identifier (RID) for the built-in Administrator. Two machines can have an Administrator ending in 500 while the preceding machine-specific portions differ.

## 2. Connect FS01 and configure DNS

Assigning the adapter to VMnet1 had selected a virtual network. Windows still reported a disconnected link.

1. Open **VM > Settings > Network Adapter** with FS01 running.
2. Confirm **Custom > VMnet1**, select **Connected** and **Connect at power on**, then apply.
3. Run `Get-NetIPConfiguration` again after Windows has had time to request an address.

<details>
<summary>Ethernet0 now had the link-local address 169.254.191.48 and no IPv4 gateway.</summary>

![Ethernet0 now had the link-local address 169.254.191.48 and no IPv4 gateway.](evidence/01-server-preparation/04-apipa.png)

</details>

Windows had selected an Automatic Private IP Addressing (APIPA) address in `169.254.0.0/16`. This was consistent with receiving no usable DHCP lease. I needed to reach `192.168.100.11/24` directly, so I configured the server on the lab subnet.

4. Run `ncpa.cpl` on FS01. Open **Ethernet0 > Properties > Internet Protocol Version 4 (TCP/IPv4) > Properties**.
5. Select **Use the following IP address** and **Use the following DNS server addresses**. Enter the values below and close the dialogs with **OK**.

| IPv4 field | Value |
| --- | --- |
| IP address | `192.168.100.12` |
| Subnet mask | `255.255.255.0` |
| Default gateway | Leave blank |
| Preferred DNS | `192.168.100.11` |
| Alternate DNS | Leave blank |

I used the existing AD DNS server. A public resolver would have no knowledge of my private domain records. A gateway would become relevant if I needed a route beyond this network.

```powershell
Get-NetIPConfiguration
Resolve-DnsName dc01.lab.test -Type A
nltest /dsgetdc:lab.test
```

<details>
<summary>FS01 used .12 with DNS .11. The A record and domain locator both led to DC01.</summary>

![FS01 used .12 with DNS .11. The A record and domain locator both led to DC01.](evidence/01-server-preparation/05-dns-and-discovery.webp)

</details>

The first command displayed the configuration actually in use. The second returned the IPv4 address of a known host, with a TTL of 3600 seconds. The third asked Windows to locate a domain controller using the domain name alone. It returned `\\DC01.lab.test`, `192.168.100.11` and `Default-First-Site-Name` for both sites. The advertised flags included LDAP, KDC, GC and WRITABLE. The interface still displayed **Unidentified network**. I could proceed with the join because discovery had succeeded.

## 3. Rename Windows and join lab.test

**On FS01 with local administrative rights.**

1. Run `sysdm.cpl`. Open **Computer Name > Change** and set the name to `FS01`. Keep Workgroup selected for this rename. Apply and restart.
2. Sign in locally. Return to **Computer Name > Change**, select **Domain** and enter `lab.test`.
3. When prompted, use a domain account authorised to join this machine. Accept the welcome message and restart.
4. Choose **Other user** if necessary and enter `.\Administrator` with the local password. The dot selects the computer's own account database.
5. Open elevated Windows PowerShell for the following comparison.

```powershell
hostname
whoami
Get-CimInstance Win32_ComputerSystem |
    Select-Object Name, Domain, PartOfDomain, DomainRole
Test-ComputerSecureChannel
Get-LocalUser -Name Administrator |
    Select-Object Name, Enabled, SID
Get-NetConnectionProfile
```

<details>
<summary>The session belonged to fs01\administrator. The member server reported True for the secure channel and DomainAuthenticated for Ethernet0.</summary>

![The session belonged to fs01\administrator. The member server reported True for the secure channel and DomainAuthenticated for Ethernet0.](evidence/02-domain-join/01-member-server.png)

</details>

| Result | What it established |
| --- | --- |
| `FS01`, `lab.test`, `True`, `3` | Windows had the intended name and was a domain member server. |
| `fs01\administrator` and the unchanged SID | Renaming changed how the local name was displayed. The account retained its identity. |
| `Test-ComputerSecureChannel` returned `True` | The member computer could use its trust relationship with the domain. |
| `DomainAuthenticated` and `Ldap` | Windows had recognised the domain network. The connectivity fields showing NoTraffic did not invalidate the successful trust test. |

The computer authenticates through `LAB\FS01$` and its machine account secret. The person at the keyboard can still be a local user. I left FS01 as a member server throughout.

### Put the computer in the correct administrative scope

**On DC01 with rights to manage the computer object.**

1. Run `dsa.msc` to open Active Directory Users and Computers. Expand **lab.test > Computers**.
2. Open **FS01 > Properties > Member Of**. The primary group should be **Domain Computers** in this default join.

<details>
<summary>The group was stored under lab.test/Users. That column describes the group location.</summary>

![The group was stored under lab.test/Users. That column describes the group location.](evidence/02-domain-join/02-primary-group.webp)

</details>

3. Close the properties window. Right-click **FS01 > Move** and select **Servers** under `lab.test`. If reproducing this in an empty domain, first create the Servers OU at the domain root.
4. In PowerShell on DC01, retrieve the computer with the additional attributes needed for this comparison.

```powershell
Get-ADComputer FS01 -Properties PrimaryGroupID, PasswordLastSet |
    Select-Object Name, DistinguishedName, SID, ObjectGUID,
                  PrimaryGroupID, PasswordLastSet, Enabled
```

<details>
<summary>The enabled FS01 object was in OU=Servers with primary group ID 515 and a domain SID ending in 1114.</summary>

![The enabled FS01 object was in OU=Servers with primary group ID 515 and a domain SID ending in 1114.](evidence/02-domain-join/03-servers-ou.png)

</details>

| Property | My result |
| --- | --- |
| DistinguishedName | `CN=FS01,OU=Servers,DC=lab,DC=test` |
| SID | `S-1-5-21-3736860243-236401197-398187521-1114` |
| ObjectGUID | `b48ed3ed-5d5d-4f4e-9d57-2fa81e8bb1e0` |
| PrimaryGroupID | `515`, Domain Computers |
| PasswordLastSet | `31/12/2026 12:22:52` |
| Enabled | `True` |

The distinguished name tells me where the object lives. Its GUID identifies the directory object, and its SID identifies the computer account in security decisions. PasswordLastSet records a time. Windows manages the computer password. An ordinary OU move preserves the account and can change which linked policies apply to it.

## 4. Prepare the data disk and sample document

**On the VMware host**, shut down FS01 cleanly. Open **Edit virtual machine settings > Add > Hard Disk**. Create a new 40 GB virtual disk and attach it to FS01. Start the server and sign in as an administrator.

1. Run `diskmgmt.msc`. Identify the new empty disk by size and state. In my VM it was **Disk 1, 40 GB, Unknown, Not Initialized**. Disk 0 already contained Windows and its boot and recovery partitions.
2. Select only the new disk in **Initialize Disk**, choose **GPT** and click **OK**. Stop if the disk contains data you need or the identity is uncertain.

<details>
<summary>The initialisation prompt had only the new 40 GB Disk 1 selected. Its space was unallocated.</summary>

![The initialisation prompt had only the new 40 GB Disk 1 selected. Its space was unallocated.](evidence/03-storage-and-folder/01-initialize-disk.webp)

</details>

3. Right-click its unallocated area and choose **New Simple Volume**. Use the available size, assign **E**, select **NTFS**, keep the default allocation unit size, enter **Data** and select quick format for the empty lab disk.
4. Finish the wizard. Initialisation created the partition table, volume creation allocated space and formatting created the file system. The drive letter gave me a path in Explorer.

<details>
<summary>Disk 1 now hosted Data (E:), a healthy 39.98 GB NTFS volume. Windows remained on Disk 0.</summary>

![Disk 1 now hosted Data (E:), a healthy 39.98 GB NTFS volume. Windows remained on Disk 0.](evidence/03-storage-and-folder/03-data-volume.webp)

</details>

A separate virtual disk helps isolate volume capacity. Both virtual disks may still consume space on the same host drive. I would need separate backups to recover from loss of the VM.

5. In File Explorer, create `E:\Shares` and then `E:\Shares\Finance`.
6. Enable file name extensions so the test document has only one `.txt` extension. Create `Finance-Test.txt` in Finance and save a short sample line. To reproduce the initial 44-byte example, use the following text in UTF-8 without a BOM or trailing newline.

```text
Finance Department - Shared File Access Test
```

The later read test shows a full stop at the end of the line. I used the same file for the different departments so a change of document would not confuse the comparison.

## 5. Find out who already had access

On FS01 I opened **Finance > Properties > Security > Advanced** before adding any groups. The owner was `FS01\Administrators`. The button said **Disable inheritance**, so inheritance was active.

<details>
<summary>Two Users entries, SYSTEM, CREATOR OWNER and two Administrators entries appeared on the new folder.</summary>

![Two Users entries, SYSTEM, CREATOR OWNER and two Administrators entries appeared on the new folder.](evidence/03-storage-and-folder/02-original-acl.webp)

</details>

I followed the entries back to `E:\` through Shares. To understand who could use the Users entries, I opened `lusrmgr.msc` on FS01 and selected **Groups > Users**.

<details>
<summary>The local Users group included Domain Users and two Windows special identities.</summary>

![The local Users group included Domain Users and two Windows special identities.](evidence/04-local-groups-and-rights/01-users-properties.webp)

</details>

```powershell
Get-LocalGroupMember -Group "Users"
```

<details>
<summary>PowerShell identified LAB\Domain Users as an Active Directory group.</summary>

![PowerShell identified LAB\Domain Users as an Active Directory group.](evidence/04-local-groups-and-rights/02-users-sources.png)

</details>

I compared the following output on FS01 and CLIENT01. I used the local administrator on each so I could see exactly which computer's groups I was inspecting.

```powershell
hostname
whoami
Get-LocalGroupMember -Group "Users"
Get-LocalGroupMember -Group "Administrators"
```

<details>
<summary>FS01 had its built-in Administrator and LAB\Domain Admins in Administrators.</summary>

![FS01 had its built-in Administrator and LAB\Domain Admins in Administrators.](evidence/04-local-groups-and-rights/03-fs01-groups.webp)

</details>

<details>
<summary>CLIENT01 also had its separate LocalAdmin account. Its Users group showed the same three direct members.</summary>

![CLIENT01 also had its separate LocalAdmin account. Its Users group showed the same three direct members.](evidence/04-local-groups-and-rights/04-client01-groups.webp)

</details>

Back in **Advanced Security Settings**, I selected the **Users** row labelled **Special**, opened **View** and switched between the basic and advanced views.

<details>
<summary>The basic view grouped the entry under Special permissions and limited its scope to folders.</summary>

![The basic view grouped the entry under Special permissions and limited its scope to folders.](evidence/04-local-groups-and-rights/06-basic-rights.webp)

</details>

<details>
<summary>The advanced view revealed Create files and Create folders. The scope excluded files.</summary>

![The advanced view revealed Create files and Create folders. The scope excluded files.](evidence/04-local-groups-and-rights/05-advanced-rights.webp)

</details>

This explained how an employee could create a folder without getting write access to an existing document. I decided to change the Finance folder's rules and leave the computer-wide membership alone. The [full investigation](permissions-and-inheritance.md) explains the implications for new files and their owners.

## 6. Set the NTFS permissions

1. On `E:\Shares\Finance` open **Properties > Security > Advanced > Disable inheritance**.
2. Choose **Convert inherited permissions into explicit permissions on this object**. Removing everything inherited would also remove the inherited SYSTEM grant.

<details>
<summary>The prompt offered a choice between retaining explicit copies and discarding inherited entries.</summary>

![The prompt offered a choice between retaining explicit copies and discarding inherited entries.](evidence/05-ntfs-permissions/01-block-inheritance.webp)

</details>

<details>
<summary>After conversion every row showed None under Inherited from and the button changed to Enable inheritance.</summary>

![After conversion every row showed None under Inherited from and the button changed to Enable inheritance.](evidence/05-ntfs-permissions/02-converted-acl.webp)

</details>

3. Keep **Administrators** and **SYSTEM** with Full control on **This folder, subfolders and files**.
4. Remove the `FS01\Users` entries for **Read & execute** and **Special**. Remove the **CREATOR OWNER** entry that would give Full control on child objects.
5. Select **Add > Select a principal**. Choose **Locations > lab.test**. Enter `DL-Finance-Modify`, click **Check Names** and select **OK**. If prompted for directory lookup credentials during a local sign-in, supply an authorised domain account.
6. Choose **Allow**, **This folder, subfolders and files**, then **Modify**. Confirm and repeat for `DL-Finance-Read` with **Read & execute**.
7. Keep **Replace all child object permission entries…** clear. I wanted inheriting children to receive the new rules without forcing a reset of separately configured child permissions. Apply and close.

<details>
<summary>The four final Allow entries covered the folder, subfolders and files. Only the two administrative identities had Full control.</summary>

![The four final Allow entries covered the folder, subfolders and files. Only the two administrative identities had Full control.](evidence/05-ntfs-permissions/03-finance-acl.png)

</details>

I had now defined local file-system rights. A client still needed an SMB share named Finance to use `\\FS01\Finance`.

## 7. Publish the folder over SMB

1. Open **Finance > Properties > Sharing > Advanced Sharing**.
2. Select **Share this folder**, set **Share name** to `Finance` and open **Permissions**.
3. Add the two domain local groups from `lab.test` and the local Administrators group from FS01. Remove the default Everyone entry if present.
4. Select each principal separately. Set the following **Allow** boxes and leave **Deny** clear.

| Group | Full Control | Change | Read |
| --- | --- | --- | --- |
| `LAB\DL-Finance-Read` | No | No | Yes |
| `LAB\DL-Finance-Modify` | No | Yes | Yes |
| `FS01\Administrators` | Yes | Yes | Yes |

<details>
<summary>Only Read was selected for the HR access group.</summary>

![Only Read was selected for the HR access group.](evidence/06-smb-share/01-share-read.webp)

</details>

<details>
<summary>Change and Read were selected for the Finance editing group.</summary>

![Change and Read were selected for the Finance editing group.](evidence/06-smb-share/02-share-change.webp)

</details>

<details>
<summary>Administrators had Full Control on the share.</summary>

![Administrators had Full Control on the share.](evidence/06-smb-share/03-share-admin.webp)

</details>

5. Confirm the permission dialog and the sharing settings, then close Properties. Keep the tests on the domain network. If the share cannot be reached at all, check name resolution and the inbound File and Printer Sharing (SMB-In) rule for the active domain profile before changing access rights.

## 8. Test the same path under three accounts

The following account view records the directory state before the transfer. I use it here to identify the test accounts. OU placement alone cannot establish their group memberships.

<details>
<summary>John, Smith and Keith were enabled in Finance, HR and IT Support respectively.</summary>

![John, Smith and Keith were enabled in Finance, HR and IT Support respectively.](evidence/07-client-tests/04-test-accounts.png)

</details>

For a fresh reproduction, open **Active Directory Users and Computers** on DC01. In each global group's **Members** tab, confirm the intended employee. In each domain local group's **Members** tab, look for the matching global group. The starting assignments are John in `GG-Finance` inside `DL-Finance-Modify`, Smith in `GG-HR` inside `DL-Finance-Read` and Keith in `GG-IT-Support` outside both Finance groups.

I used CLIENT01 for access tests. Sign out fully between accounts and sign in with the intended domain identity. Use an ordinary PowerShell window or Explorer in that session. Avoid supplying different credentials to Explorer, which could test the wrong account.

### John in Finance

1. Sign in as `LAB\john`. Enter `\\FS01\Finance` in File Explorer.
2. Create `John-Test.txt` in the same folder and save text. Reopen it and save a change.
3. Open the existing test document. Make a small edit such as adding a final full stop, save and close it. Compare **Properties > Details** on both files.

<details>
<summary>Explorer showed the Finance share on FS01 and the original 44-byte document.</summary>

![Explorer showed the Finance share on FS01 and the original 44-byte document.](evidence/07-client-tests/01-browse-finance.webp)

</details>

<details>
<summary>John-Test.txt showed LAB\john as owner with creation at 14:35 and modification at 14:36.</summary>

![John-Test.txt showed LAB\john as owner with creation at 14:35 and modification at 14:36.](evidence/07-client-tests/03-john-file.webp)

</details>

<details>
<summary>Finance-Test.txt retained Administrators as owner and showed 45 bytes at 14:37.</summary>

![Finance-Test.txt retained Administrators as owner and showed 45 bytes at 14:37.](evidence/07-client-tests/02-existing-file.webp)

</details>

The captures place the new file before the final saved edit of the original. The size change and the two owners document different aspects of the test. The properties are not an audit trail. I did not use deletion as a recorded success criterion.

### Smith in HR

Sign out and sign in as `LAB\Smith`. Open PowerShell in the share directory. If starting from the home directory, use `Set-Location '\\FS01\Finance'` to reproduce the working path visible in the capture.

```powershell
hostname
whoami
Get-Content ./Finance-Test.txt
Add-Content ./Finance-Test.txt -Value "Smith update file from Finance folder"
```

<details>
<summary>CLIENT01 showed lab\smith. Get-Content returned the line and Add-Content returned PermissionDenied.</summary>

![CLIENT01 showed lab\smith. Get-Content returned the line and Add-Content returned PermissionDenied.](evidence/07-client-tests/05-smith-read-only.webp)

</details>

`Get-Content` displayed `Finance Department - Shared File Access Test.` The append request failed with `UnauthorizedAccessException`. Smith had enough access to open this document. The failed append demonstrated the write boundary on the same file.

### Keith in IT Support

Sign out and sign in as `LAB\Keith`. Enter `\\FS01\Finance` directly in Explorer. An ordinary IT Support account has no automatic business requirement to read Finance files.

<details>
<summary>Windows refused access to the Finance share at the point of opening it.</summary>

![Windows refused access to the Finance share at the point of opening it.](evidence/07-client-tests/06-permission-denied.webp)

</details>

The error belongs to the Keith test sequence. The dialog omits the username and does not isolate SMB from NTFS. For a future support record I would capture the identity alongside the refusal.

## 9. Change the employee's role without editing the share

The transfer has an administrative side and an access side. The steps below reproduce both. My final capture verifies the session groups and file operations.

1. On DC01 open `dsa.msc`. Under **Employees > Finance**, right-click **John > Move** and choose **Employees > HR**. In the account's **Properties > Organization**, set **Department** to `HR` if recording the department change.
2. Under **Member Of**, remove `GG-Finance` and add `GG-HR`. Keep the usual Domain Users primary group. Leave the domain local groups attached to their global groups and keep the FS01 permissions unchanged.
3. Sign John out of CLIENT01 and sign back in while DC01 is available. Locking and unlocking would reuse the existing session.
4. In the new session, display the identity and filter the group list to the lab's global and domain local names. Read and attempt to update the same file.

```powershell
whoami
whoami /groups | findstr /i "GG- DL-"
Get-Content "\\FS01\Finance\Finance-Test.txt"
Add-Content "\\FS01\Finance\Finance-Test.txt" -Value "John after transfer to HR"
```

<details>
<summary>The current user was lab\john. GG-HR and DL-Finance-Read were enabled. The read succeeded and the append was denied.</summary>

![The current user was lab\john. GG-HR and DL-Finance-Read were enabled. The read succeeded and the append was denied.](evidence/08-employee-transfer/01-john-hr-session.webp)

</details>

The filter uses the naming convention in this lab. It hides unrelated groups. It gave me a quick way to compare the expected role with the current token. The file operations then tested the result over SMB.

| Before the transfer | Last recorded session |
| --- | --- |
| John worked through the Finance editing group | John had the HR reading group |
| The share contained a document owned by John and an edited test file | John could still read the original and could no longer append to it |

My last verified state is John's read-only access. If I need the initial Finance scenario again, I can restore John's original global membership and any changed account metadata, then start a fresh session. The folder and share rules can stay in place.
