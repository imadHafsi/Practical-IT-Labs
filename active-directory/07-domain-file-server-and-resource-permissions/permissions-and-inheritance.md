# Who could already use the Finance folder?

[Lab overview](README.md) · [Practical walkthrough](practical-walkthrough.md) · [Revision questions](quick-reference.md)

Before I shared `E:\Shares\Finance`, I expected to add two groups and move on. Then I noticed that Users already had two Allow entries. If I added Finance and HR without understanding those entries, I could end up giving other employees rights I never intended.

I investigated the **NTFS permissions before publication**. At that stage there was no Finance share to test. The potential access described below concerns the file system and assumes the relevant location can be reached.

## Reading the six entries

In **Properties > Security > Advanced**, I read across each row. An access control entry (ACE) identifies a principal, the rights allowed or denied, and the objects to which the rule applies. Together, the access entries form the discretionary access control list (DACL).

<details>
<summary>The original owner was FS01\Administrators. Five of the six entries showed the data volume as their source.</summary>

![The original owner was FS01\Administrators. Five of the six entries showed the data volume as their source.](evidence/03-storage-and-folder/02-original-acl.webp)

</details>

| Principal | Allow | Inherited from | Applies to |
| --- | --- | --- | --- |
| `FS01\Administrators` | Full control | None | This folder only |
| `FS01\Administrators` | Full control | `E:\` | This folder, subfolders and files |
| `SYSTEM` | Full control | `E:\` | This folder, subfolders and files |
| `CREATOR OWNER` | Full control | `E:\` | Subfolders and files only |
| `FS01\Users` | Read & execute | `E:\` | This folder, subfolders and files |
| `FS01\Users` | Special | `E:\` | This folder and subfolders |

The two Administrators entries had different scopes. If I had kept only the explicit one, I would have kept administrative control of Finance itself without that entry supplying the same grant to files below it.

Why did the source column say `E:\` when the parent was `E:\Shares`? Shares passed on inheritable rules originating at the volume root. A file beneath Finance can receive a rule only when its scope includes files and the inheritance path permits it.

## What did Users mean on this server?

I opened **Local Users and Groups > Groups > Users** on FS01. I had associated the word *local* with the accounts inside the group. In practice, it tells me where the group is managed. Its members can include identities from the domain.

<details>
<summary>The only directly listed LAB group was Domain Users. The other entries were Windows special identities.</summary>

![The only directly listed LAB group was Domain Users. The other entries were Windows special identities.](evidence/04-local-groups-and-rights/01-users-properties.webp)

</details>

<details>
<summary>Get-LocalGroupMember showed ActiveDirectory for Domain Users and Unknown for both special identities.</summary>

![Get-LocalGroupMember showed ActiveDirectory for Domain Users and Unknown for both special identities.](evidence/04-local-groups-and-rights/02-users-sources.png)

</details>

| Direct member | Why it mattered |
| --- | --- |
| `LAB\Domain Users` | A domain group that includes ordinary domain users through their usual primary group membership. The domain join added the group as a unit, so there was no separate John or Smith row. |
| `NT AUTHORITY\Authenticated Users` | Windows includes SID `S-1-5-11` in qualifying authenticated sessions, including ordinary authenticated SMB access. It can provide another route into local Users. |
| `NT AUTHORITY\INTERACTIVE` | SID `S-1-5-4` represents an interactive logon. Signing in interactively on CLIENT01 does not turn a network connection to FS01 into an interactive sign-in on FS01. |

The `Unknown` source label did not mean the last two entries were deleted users. Both had well-known identifiers. Windows determines whether those identities apply from the logon context.

### Why was Domain Users the only LAB group there?

The default member-computer join places Domain Users in local Users and Domain Admins in local Administrators. This gives a broad baseline while keeping the local groups independently manageable. Windows has no rule in my lab that copies every departmental group into Users. The business relationships stay in AD.

I checked the same two local groups on both computers.

<details>
<summary>On FS01 the Administrators group contained the local Administrator and LAB\Domain Admins.</summary>

![On FS01 the Administrators group contained the local Administrator and LAB\Domain Admins.](evidence/04-local-groups-and-rights/03-fs01-groups.webp)

</details>

<details>
<summary>CLIENT01 had the same domain mappings plus CLIENT01\LocalAdmin in its own Administrators group.</summary>

![CLIENT01 had the same domain mappings plus CLIENT01\LocalAdmin in its own Administrators group.](evidence/04-local-groups-and-rights/04-client01-groups.webp)

</details>

The comparison let me reason about three changes without making any of them.

| Hypothetical action | Consequence under the observed memberships |
| --- | --- |
| Add John directly to `FS01\Administrators` | He gains local administrator membership on FS01 only. The change does not add him to Domain Admins. |
| Add John to `LAB\Domain Admins` | After the relevant sessions refresh, he has administrative membership on both machines and extensive domain privileges. That would be excessive for document access. |
| Remove `LAB\Domain Users` from `FS01\Users` | Authenticated Users can still give John membership. Other resources on FS01 could also be affected. |

To manage the server-wide membership, an administrator could open `lusrmgr.msc` on FS01, choose **Groups > Users > Properties** and use **Add** or select a direct member and choose **Remove**. I left these memberships unchanged. The requirement concerned one folder, so the folder was the appropriate place to narrow access.

## What did Special allow?

I opened the second Users entry. The basic view gave me a label. The advanced view showed the two checked rights and, crucially, the scope **This folder and subfolders**.

<details>
<summary>The basic view did not identify which individual rights made up Special permissions.</summary>

![The basic view did not identify which individual rights made up Special permissions.](evidence/04-local-groups-and-rights/06-basic-rights.webp)

</details>

<details>
<summary>The two selected rights applied to directories, excluding individual files.</summary>

![The two selected rights applied to directories, excluding individual files.](evidence/04-local-groups-and-rights/05-advanced-rights.webp)

</details>

| Label in Windows | Meaning on a folder | Meaning on a file |
| --- | --- | --- |
| Create files / write data | Create a file inside the directory | Write data to the file |
| Create folders / append data | Create a child directory | Append data to the file |

I initially read the words *write data* and assumed they applied to `Finance-Test.txt`. The scope resolved that ambiguity. This entry applied to directories, so it could permit creating `Finance\Reports` or a new file without permitting an edit to an existing file. Another applicable entry could still grant that edit.

Removing only Read & execute would leave the creation rights behind. Removing only Special would leave broad read access. I needed to remove both grants to meet the department requirement.

### What about files employees create themselves?

The inherited CREATOR OWNER entry was a placeholder. When inherited by a new object, it could give its creator Full control, a wider grant than the Modify access I wanted for the team. I removed that grant from the design. Ownership still matters. By default an owner can generally change an object's permissions, and removing CREATOR OWNER does not remove all owner rights or change existing owners.

I could see that distinction later in the share. The test document owned by Administrators kept its owner after an edit. John's new file showed his account. Neither owner field is evidence of who last saved an edit.

## Choosing what to keep when blocking inheritance

<details>
<summary>I could copy the inherited entries or remove them together.</summary>

![I could copy the inherited entries or remove them together.](evidence/05-ntfs-permissions/01-block-inheritance.webp)

</details>

| Choice | Immediate effect on my original list | Future inheritance from Shares |
| --- | --- | --- |
| Convert | Preserve the inherited rights as explicit grants on Finance | Blocked |
| Remove | Discard the five inherited entries, including SYSTEM and the inheritable Administrators entry | Blocked |

I chose **Convert** because I wanted to edit from a working baseline. On this all-Allow list, converting alone gave me no reason to expect John's practical access to change. The display went from six entries to five with one Administrators row covering the folder and descendants. I checked the scope because the number of rows alone could not tell me whether child objects were covered.

<details>
<summary>The converted list still included both Users grants. Every source was None.</summary>

![The converted list still included both Users grants. Every source was None.](evidence/05-ntfs-permissions/02-converted-acl.webp)

</details>

Blocking inheritance **into** Finance left the parent Shares unchanged. Finance could still pass its own inheritable rules **down** to files and folders. A child with blocked inheritance or separate explicit grants deserves its own inspection if it behaves differently. I did not force a replacement of every child ACL.

<details>
<summary>I retained SYSTEM and Administrators and attached the two resource groups to Finance.</summary>

![I retained SYSTEM and Administrators and attached the two resource groups to Finance.](evidence/05-ntfs-permissions/03-finance-acl.png)

</details>

## Combining permissions at the right level

My earlier shortcut, “the lowest permission wins”, had mixed two questions. First I need to know what an identity can do at each layer. Then I need to know whether the requested operation passes both layers. These examples assume applicable Allow entries and no Deny.

| Example | Result and reason |
| --- | --- |
| NTFS Read from Users plus NTFS Modify from Finance on the same file | The applicable Allow rights accumulate. John can modify the file. |
| NTFS Modify with SMB Read | A network read succeeds. A network write fails at the share restriction. |
| NTFS Read with SMB Change | The share permits writing, but the file system does not. |
| NTFS Modify with SMB Change | Both permit an ordinary content edit. Modify also includes deletion of objects it covers. It does not itself grant Change permissions or Take ownership. |
| Local file access on FS01 | The local path uses the file-system check without the Finance share check. |

Read & execute on NTFS also includes execution where applicable. My HR test concerned reading and appending to a text file. It did not test an execution restriction.

For a new support case I would identify the failed operation first. If one file behaves differently, I would compare its **Security > Advanced** entries with the folder. If every file is readable but saving always fails, I would check the user's groups and both permission layers. The **Effective Access** tab on a local file can help assess file-system rights. A test through the actual UNC path still matters.

[Continue with the SMB share and employee tests](practical-walkthrough.md#7-publish-the-folder-over-smb)
