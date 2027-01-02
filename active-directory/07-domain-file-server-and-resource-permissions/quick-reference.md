# Reviewing domain file access

[Lab overview](README.md) · [Walkthrough](practical-walkthrough.md) · [Permission details](permissions-and-inheritance.md)

I use these questions to reconstruct the path from an employee account to a file operation. Each answer opens independently.

## Server preparation

<details>
<summary>1. Why give Finance a separate server?</summary>

I can manage storage, shares and maintenance independently of DC01. I also avoid running the employee file workload on the domain controller. A shared physical host remains a common failure point.

</details>

<details>
<summary>2. What did a full clone give me?</summary>

An independent copy of the virtual disk. Sysprep generalisation prepared the Windows installation to generate a new machine identity at first start.

</details>

<details>
<summary>3. Why did hostname return WIN-KSD01TT9J4Q?</summary>

The VMware name labels the VM. Windows had generated its own name during setup. I renamed it inside Windows.

</details>

<details>
<summary>4. What did WORKGROUP and PartOfDomain False tell me?</summary>

The server was still standalone. Its Administrator belonged to the local account database.

</details>

<details>
<summary>5. Does a matching RID of 500 mean two Administrator accounts are identical?</summary>

No. The full SID includes the issuing machine or domain prefix. The final RID identifies the built-in Administrator within that scope.

</details>

<details>
<summary>6. What should I inspect when Windows reports Disconnected on VMnet1?</summary>

Check the virtual adapter's Connected setting and its assigned VMnet. Connect at power on controls future starts. Address configuration comes after link connectivity.

</details>

<details>
<summary>7. Why did I get 169.254.191.48?</summary>

Windows selected a link-local APIPA address when it had no usable IPv4 lease. That alone cannot distinguish an absent DHCP server from an unreachable one.

</details>

<details>
<summary>8. Could I reach 192.168.100.11 directly with that address in this topology?</summary>

No. The link-local address and DC01's address are on different IPv4 networks, with no route connecting them in the lab.

</details>

<details>
<summary>9. Does running DNS automatically supply addresses to clients?</summary>

DNS resolves names and service records. DHCP supplies leases and can distribute settings such as DNS server addresses.

</details>

<details>
<summary>10. Why use a stable IP when employees type a name?</summary>

A predictable endpoint makes records, network rules and troubleshooting easier to maintain. A reservation could also provide stability where DHCP is available.

</details>

<details>
<summary>11. Why was the gateway blank?</summary>

All required hosts shared `192.168.100.0/24`. They could communicate directly. Off-subnet connectivity would need a route.

</details>

<details>
<summary>12. Why point FS01 to .11 instead of itself?</summary>

DC01 hosted DNS for `lab.test`. FS01 needed a resolver that knew the domain's records.

</details>

<details>
<summary>13. How do the A lookup and nltest differ?</summary>

The A query resolves one known host. `nltest /dsgetdc:lab.test` asks Windows to locate a domain controller. Success in both still leaves the domain join to perform.

</details>
## Membership and identity

<details>
<summary>14. Did FS01 need AD DS or promotion?</summary>

A member-server join was enough to use domain identities on the ACL. DC01 continued to provide directory services.

</details>

<details>
<summary>15. What does the dot in .\Administrator select?</summary>

The local computer. After renaming, `whoami` returned `fs01\administrator`.

</details>

<details>
<summary>16. Can a member server still have local users?</summary>

Yes. FS01 retained its local accounts after joining, including the same local Administrator SID.

</details>

<details>
<summary>17. Which account establishes the secure channel?</summary>

The computer account `LAB\FS01$` uses a machine secret. The administrator running the test can be signed in locally.

</details>

<details>
<summary>18. How do I interpret DomainRole?</summary>

0 and 1 denote standalone and member workstations. 2 and 3 denote standalone and member servers. 4 and 5 are the legacy backup and primary domain controller labels. FS01 returned 3.

</details>

<details>
<summary>19. What profile did Windows select after domain authentication?</summary>

`DomainAuthenticated` with authentication kind `Ldap`. The displayed NoTraffic values did not override the successful secure channel result.

</details>

<details>
<summary>20. Where does a new computer normally appear?</summary>

With the default location unchanged, no prestaged account and no explicit OU, it goes into the Computers container. I moved FS01 into Servers.

</details>

<details>
<summary>21. What distinguished name confirmed the move?</summary>

`CN=FS01,OU=Servers,DC=lab,DC=test`. The previous location would use `CN=Computers`.

</details>

<details>
<summary>22. Does lab.test/Users in Member Of place FS01 there?</summary>

That column identifies the location of Domain Computers. I inspect the computer's own distinguished name for its location.

</details>

<details>
<summary>23. Which primary group did FS01 share with CLIENT01?</summary>

Domain Computers, RID 515. A typical writable DC such as DC01 uses Domain Controllers, RID 516.

</details>

<details>
<summary>24. Why was the computer's AD SID different from the local Administrator SID?</summary>

The domain issued the computer account SID, ending in 1114. The local machine issued the Administrator SID, ending in 500. John's domain SID shares the domain prefix with the computer account.

</details>

<details>
<summary>25. What does PasswordLastSet on FS01 tell me?</summary>

It records when the computer account password was set. It neither displays the password nor records the last user sign-in.

</details>

<details>
<summary>26. What can moving FS01 into Servers change?</summary>

It changes the distinguished name and can bring computer policies linked there into scope. A policy linked only there would normally exclude CLIENT01 outside that branch. The move creates no share.

</details>
## Storage and local groups

<details>
<summary>27. Why did the new disk initially have no drive letter?</summary>

It had unallocated space. I initialised the disk, created a volume, formatted it and assigned E.

</details>

<details>
<summary>28. How do GPT and NTFS differ?</summary>

GPT describes the partition layout. NTFS organises files and stores their security descriptors. FAT32 cannot store the NTFS access rules used here.

</details>

<details>
<summary>29. If E fills, must C also be full?</summary>

No. They are separate volumes. Both virtual disks can still depend on free space on the same host.

</details>

<details>
<summary>30. Why did a new Finance folder already have permissions?</summary>

It inherited applicable entries from its parent. The source column traced several entries to the root through Shares.

</details>

<details>
<summary>31. Is FS01\Users another name for LAB\Domain Users?</summary>

They are distinct groups. The domain group appeared as a direct member of the local group.

</details>

<details>
<summary>32. Why did only Domain Users appear under LAB in local Users?</summary>

The standard join maps Domain Users into Users. Departmental groups remain in AD unless deliberately added. The other two entries were special identities.

</details>

<details>
<summary>33. Why did Get-LocalGroupMember show Unknown twice?</summary>

The entries were the well-known Authenticated Users and INTERACTIVE identities. The source label alone is insufficient to diagnose a broken account.

</details>

<details>
<summary>34. Does signing into CLIENT01 make me interactive on FS01 over SMB?</summary>

No. FS01 handles the connection as a network logon. An authenticated network session can still qualify for Authenticated Users.

</details>

<details>
<summary>35. Would removing Domain Users reliably exclude John from local Users?</summary>

No. The qualifying Authenticated Users identity can supply another path. A server-wide change might also affect unrelated resources.

</details>

<details>
<summary>36. Where could I change local membership if required?</summary>

On FS01 in `lusrmgr.msc` under Groups, open Users and use Add or Remove. I left it unchanged for this folder-specific requirement.

</details>

<details>
<summary>37. Why did Domain Admins appear on both machines?</summary>

The default join adds that group to each member's local Administrators. Changing its membership can affect many machines after session renewal.

</details>

<details>
<summary>38. Would adding John to FS01 Administrators also elevate him on CLIENT01?</summary>

No. Direct membership applies on FS01. It does not make the user a domain administrator.

</details>
## Inheritance and individual rights

<details>
<summary>39. Why were there two Administrators entries?</summary>

One applied explicitly to Finance only. The inherited one also covered subfolders and files.

</details>

<details>
<summary>40. Which action keeps the current inherited rules available for editing?</summary>

Disable inheritance and choose Convert. The source becomes None because the copies are explicit.

</details>

<details>
<summary>41. Would Convert alone remove Users or reduce John's rights here?</summary>

No. It preserved the applicable Allow grants. I still needed to remove the entries I did not want.

</details>

<details>
<summary>42. Would Remove keep SYSTEM automatically?</summary>

No. SYSTEM's only original entry was inherited. Remove would also discard the inheritable Administrators entry.

</details>

<details>
<summary>43. Will future rules from Shares flow into Finance after conversion?</summary>

No. Finance blocks incoming inheritance. Shares keeps its own configuration.

</details>

<details>
<summary>44. Can Finance-Test.txt still inherit from Finance?</summary>

Yes, provided inheritance is enabled on the file and the rule covers files. The parent blocking incoming rules does not prevent it passing rules down.

</details>

<details>
<summary>45. Why leave Replace all child object permission entries clear?</summary>

Forcing replacement can remove individually assigned permissions on children. I wanted normal inheritance without resetting exceptions.

</details>

<details>
<summary>46. Can I create a folder without editing an existing file?</summary>

Yes. The special Users entry granted creation rights on directories. Writing to an existing file requires applicable rights on that file.

</details>

<details>
<summary>47. Why remove both Users entries?</summary>

One allowed reading and execution. The other allowed creation on directories. Leaving either could grant unintended access.

</details>

<details>
<summary>48. Why keep SYSTEM and Administrators?</summary>

Local services may need access and administrators need to maintain the folder, its contents and its permissions.

</details>

<details>
<summary>49. Why remove CREATOR OWNER?</summary>

Its inheritable Full control grant exceeded the team editing rights I wanted. Ownership still has consequences, including the owner's usual ability to change permissions.

</details>

<details>
<summary>50. Does Modify include Delete and Change permissions?</summary>

Modify includes Delete for covered objects. It does not itself include Change permissions or Take ownership. Other grants or ownership can affect the result.

</details>

<details>
<summary>51. Which scope covers the whole Finance tree?</summary>

This folder, subfolders and files. Children with protected ACLs can be exceptions.

</details>
## Sharing and effective access

<details>
<summary>52. Does creating E:\Shares\Finance publish it?</summary>

No. I created an SMB share named Finance to provide `\\FS01\Finance`.

</details>

<details>
<summary>53. Why assign the DL groups instead of GG-Finance directly?</summary>

The global group describes the job function. The domain local group represents the access level on a particular resource. I can change who qualifies without rewriting folder entries.

</details>

<details>
<summary>54. What does Read plus Modify on the same NTFS file give John?</summary>

Applicable Allow rights accumulate without a conflicting Deny. Modify includes the read rights in this example.

</details>

<details>
<summary>55. What happens with Share Read and NTFS Modify?</summary>

A network edit fails because the share permits only reading. Local access on FS01 uses the file-system permissions.

</details>

<details>
<summary>56. What happens with Share Change and NTFS Read?</summary>

The file system still prevents a write. Each requested operation must pass both layers.

</details>

<details>
<summary>57. What did the two employee groups receive?</summary>

`DL-Finance-Modify` received SMB Change and Read with NTFS Modify. `DL-Finance-Read` received SMB Read with NTFS Read & execute.

</details>

<details>
<summary>58. Did I need an explicit Deny for IT Support?</summary>

No. Without an applicable grant the request fails. An unnecessary Deny could conflict with later authorised access.

</details>

<details>
<summary>59. Does a successful browse prove editing rights?</summary>

No. Opening the directory, reading a document, creating a file and appending data are separate operations.

</details>

<details>
<summary>60. Can I identify the last editor from Owner?</summary>

No. The original document kept Administrators as owner after its size changed. John owned the new document. Attribution of individual writes requires separate evidence.

</details>

<details>
<summary>61. Why did Smith read Finance files without direct Finance membership?</summary>

His role group `GG-HR` was nested in `DL-Finance-Read`. The resource grant applied through that chain.

</details>

<details>
<summary>62. Why was Smith's red PowerShell error a successful test?</summary>

The same session read the file and received PermissionDenied on append. That matched the HR requirement.

</details>

<details>
<summary>63. What did the refusal dialog prove about Keith?</summary>

It established a refusal at the requested path. The dialog alone lacks the username and the specific layer responsible.

</details>
## Transfers and support decisions

<details>
<summary>64. Would an OU move and a Department update revoke Modify by themselves?</summary>

No. Under this group-based design the old grant continues while the Finance group path remains effective.

</details>

<details>
<summary>65. What if John joined HR but remained in Finance?</summary>

The read group would add no restriction. His existing Finance membership would still supply editing rights at both layers.

</details>

<details>
<summary>66. Why start a fresh session after changing membership?</summary>

The existing sign-in token can retain previous memberships and SMB connections can persist. A full sign-out and sign-in gives the new test a fresh identity context.

</details>

<details>
<summary>67. What did John's final test show?</summary>

The filtered list showed `GG-HR` and `DL-Finance-Read`. Reading succeeded and appending failed on the original UNC path. The output does not show the Department field.

</details>

<details>
<summary>68. Where would I start if one document alone refused editing?</summary>

Compare the document's own ACL and inheritance with a working file. Check whether the application also needs to create or rename a temporary file.

</details>

<details>
<summary>69. Where would I start if no employee could reach the share?</summary>

Confirm the UNC name, server availability, DNS, SMB connectivity and share existence before editing individual group memberships.

</details>

## Commands I use to answer specific questions

| Question | Command | Where |
| --- | --- | --- |
| Which session am I testing? | `whoami` | CLIENT01 |
| Which groups are in the current token? | `whoami /groups` | CLIENT01 |
| Does the document open for this user? | `Get-Content '\\FS01\Finance\Finance-Test.txt'` | CLIENT01 |
| Which DNS server is configured? | `Get-NetIPConfiguration` | FS01 |
| Can Windows discover a DC? | `nltest /dsgetdc:lab.test` | FS01 |
| Is the member trust working? | `Test-ComputerSecureChannel` | FS01, elevated |
| Who belongs directly to local Users? | `Get-LocalGroupMember -Group Users` | FS01 |
| Where is the computer object? | `Get-ADComputer FS01` | DC01 |

## Microsoft references

- [Domain join and local group membership](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-wkst/d977c57c-42f1-4bd1-a771-6b5e61c3d583)
- [Special identities](https://learn.microsoft.com/en-us/windows/security/identity-protection/access-control/special-identities)
- [DACLs and ACEs](https://learn.microsoft.com/en-us/windows/win32/secauthz/dacls-and-aces)
- [File access rights and their directory equivalents](https://learn.microsoft.com/en-us/windows/win32/fileio/file-access-rights-constants)
- [FileSystemRights definitions](https://learn.microsoft.com/en-us/dotnet/api/system.security.accesscontrol.filesystemrights)
- [SMB shares and access levels](https://learn.microsoft.com/en-us/powershell/module/smbshare/new-smbshare)
