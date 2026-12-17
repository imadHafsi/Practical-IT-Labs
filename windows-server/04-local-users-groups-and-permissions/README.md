# Local Users, Groups and Permissions

## Introduction

Before deploying Active Directory, I wanted to understand how standalone Windows identity and access control work. I created a local standard user and a support group, assigned resource permissions, and tested the account lifecycle.

The [practical walkthrough](practical-walkthrough.md) explains how to reproduce the exercises. The [quick reference](quick-reference.md) summarises the commands and concepts.

## Lab Objectives

- Inspect built-in local accounts and security groups.
- Create a standard user and manage local group membership.
- Understand SIDs, RIDs and access tokens.
- Configure group-based NTFS permissions and test least privilege.
- Practise password reset, account disabling and re-enabling.
- Compare SMB share permissions with NTFS permissions through five controlled tests.

## Lab Environment

| Component | Configuration |
|---|---|
| Server | SERVER1 — Windows Server 2025 Standard Evaluation (Desktop Experience) |
| Membership | WORKGROUP |
| Data volume | E: — NTFS, 25 GiB |
| Administrative account | SERVER1\Administrator |
| Test account | SERVER1\Ahmed |
| Custom group | SERVER1\IT-Support |
| Test folder | `E:\IT-Support` |

## Contents

- [Local identity and SAM](#1-local-identity-and-sam)
- [Local Users, Groups and Security Identifiers](#2-local-users-groups-and-security-identifiers)
- [Group-Based NTFS Permissions](#3-group-based-ntfs-permissions)
- [Password Reset and Account Lifecycle](#4-password-reset-and-account-lifecycle)
- [Lessons learned](#5-lessons-learned)
- [SMB File Sharing and Effective Permissions](#6-smb-file-sharing-and-effective-permissions)

## 1. Local identity and SAM

Local accounts are maintained by the Security Accounts Manager (SAM) on a standalone Windows computer. Domain identities are managed centrally by AD DS and are outside this lab. A SID identifies a security principal; its final component is the RID. Renaming a user preserves identity; recreating a deleted user produces a different SID. The rename/delete experiment was deliberately not performed.

## 2. Local Users, Groups and Security Identifiers

Before installing AD DS, I explored local identities. `Get-LocalUser` showed the built-in Administrator enabled and Guest, DefaultAccount and WDAGUtilityAccount disabled. The Administrators group initially contained only SERVER1\Administrator.

I created a standard local account, Ahmed, through Local Users and Groups (`lusrmgr.msc`). I then created the local security group IT-Support and added Ahmed using PowerShell. Ahmed was a member of Users and IT-Support, not Administrators. PowerShell showed different SIDs for the account and group, ending in 1001 and 1002 respectively.

The local account and custom group share the same machine-specific SID prefix but have different RIDs. A group name does not automatically grant privileges: access must be assigned explicitly.

| Built-in group | Purpose |
|---|---|
| Administrators | Local administration |
| Users | Standard user access |
| Event Log Readers | Read permitted event logs |
| Backup Operators | Backup and restore operations |
| Remote Desktop Users | Remote logon, subject to policy |
| Network Configuration Operators | Limited network administration |

The presence of a built-in group does not prove that its associated server role is installed. Local groups do not have the same Enabled property as local user accounts.

### Practical evidence

**Built-in local accounts and security groups.**

![Built-in local accounts and security groups.](evidence/01-local-users.webp)

**Initial Administrators membership and current identity.**

![Initial Administrators membership and current identity.](evidence/02-admin-membership.webp)

**Ahmed account, SID and standard group membership.**

![Ahmed account, SID and standard group membership.](evidence/03-ahmed.webp)

**Custom group creation, membership and group SID.**

![Custom group creation, membership and group SID.](evidence/04-it-support.webp)

## 3. Group-Based NTFS Permissions

I created `E:\IT-Support` and configured its NTFS ACL to grant access through group membership rather than assigning individual permissions to Ahmed. I disabled inheritance by converting inherited entries to explicit entries, retained SYSTEM and Administrators, removed unnecessary entries and granted the IT-Support group Modify access.

| Principal | Permission | Inheritance from parent |
|---|---|---|
| SYSTEM | Full Control | No |
| BUILTIN\Administrators | Full Control | No |
| SERVER1\IT-Support | Modify, Synchronize | No |

`icacls` showed (OI)(CI) on all three entries, allowing inheritance by files and subfolders. The entries themselves were explicit on the folder. Modify permits reading, writing and deleting but does not normally grant permission to change the ACL or take ownership.

I launched PowerShell using `runas` as Ahmed and inspected `whoami` and `whoami /groups`. The IT-Support group appeared in the access token as enabled, and the session had medium integrity.

| Test as Ahmed | Actual result |
|---|---|
| Create Ticket01.txt | Successful |
| Write and read test text | Successful |
| Delete test file | Command completed without error; absence not separately checked |
| Create another local user | System error 5 — Access is denied |

The test file contained a sample message, not a real support ticket. This demonstrates that a user can have delegated file access without local administrator privileges. This original local exercise does not establish access to every other folder; the SMB extension below tests share permissions separately.

### Practical evidence

**Explicit folder ACL and inheritable Modify permission.**

![Explicit folder ACL and inheritable Modify permission.](evidence/05-ntfs-acl.webp)

**Ahmed access token, file operations and denied administrative operation.**

![Ahmed access token, file operations and denied administrative operation.](evidence/06-access-token-and-tests.webp)

## 4. Password Reset and Account Lifecycle

In a simulated forgotten-password scenario, I reset Ahmed's password and verified a new PowerShell session could authenticate as SERVER1\Ahmed. The account properties showed PasswordLastSet on 13 December 2026 at 10:59:56 AM. Authentication with the new password succeeded; rejection of the old password was not separately tested.

I then disabled Ahmed and attempted a new `runas` session. Authentication failed with error 1327 (account restrictions). After re-enabling the account, the same test succeeded. The SID remained unchanged and IT-Support membership was preserved.

A password change normally requires the current password, while an authorised administrative reset does not. Unlike deletion, disabling preserves the existing account identity and group memberships. Disabling an account prevents new authentication under ordinary conditions but does not necessarily terminate existing sessions or revoke existing access tokens immediately. This distinction matters when handling employee offboarding or compromised accounts.

### Practical evidence

**PasswordLastSet timestamp.**

![PasswordLastSet timestamp.](evidence/07-password-reset.webp)

**Successful Ahmed session after password reset.**

![Successful Ahmed session after password reset.](evidence/08-password-reset-authentication.webp)

**Enabled flag changes while SID remains unchanged.**

![Enabled flag changes while SID remains unchanged.](evidence/09-account-disabled.webp)

**RUNAS error 1327 while account is disabled.**

![RUNAS error 1327 while account is disabled.](evidence/10-authentication-denied.webp)

**Re-enabled account, preserved group membership and successful authentication.**

![Re-enabled account, preserved group membership and successful authentication.](evidence/11-account-restored.webp)

## 5. Lessons learned

Group membership can provide access to a folder without granting administrative rights. New sign-ins refresh the access token. Disabling an account prevents new authentication but may not terminate existing sessions. Resetting a password does not create a new identity. The test file was a simulated support resource, not a real incident.

## 6. SMB File Sharing and Effective Permissions

I extended the original NTFS exercise to compare local disk access with SMB access from AERO. I configured group-based share permissions, inspected SMB services and firewall rules, authenticated with SERVER1\Ahmed and verified SMB 3.1.1 (signed, not SMB-encrypted).

[SMB and effective permissions — practical walkthrough](smb-and-share-permissions.md)

| Test | Access | Share | NTFS | Observed result |
|---|---|---|---|---|
| 01 | Local | Read (not applied) | Modify | Create, write, read successful |
| 02 | SMB | Read | Modify | Read successful; create/rename denied |
| 03 | SMB | Change | Modify | Create, rename, delete successful; data present |
| 04 | Local and SMB | Change | Read | Local write/create denied; SMB rename/create denied; read successful on both |
| 05 | SMB | Full Control | Modify | File creation successful; folder permission changes denied |

I verified inheritance on the existing file and distinguished ownership from data access. The final recursive ACL check showed IT-Support Modify and SYSTEM/Administrators Full Control, with inherited permissions on both files. The temporary share and test files were removed and the client connection disconnected.


![Smb connection](evidence/smb-and-share-permissions/authentication/02-smb-connection.webp)

![Share read rename denied](evidence/smb-and-share-permissions/permissions/03-share-read-rename-denied.webp)

![Change create rename](evidence/smb-and-share-permissions/permissions/08-change-create-rename.webp)

![Child acl owner](evidence/smb-and-share-permissions/permissions/12-child-acl-owner.webp)

![Local read write denied](evidence/smb-and-share-permissions/permissions/16-local-read-write-denied.png)

![Acl save denied](evidence/smb-and-share-permissions/permissions/20-acl-save-denied.webp)

![Final acl](evidence/smb-and-share-permissions/permissions/22-final-acl.webp)
